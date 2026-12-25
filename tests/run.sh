#!/usr/bin/env bash
set -euo pipefail
export ANSIBLE_PIPELINING=true

image=${1:?usage: tests/run.sh <image>, for example ubuntu:24.04 or debian:13}
cd "$(dirname "$0")/.."

case $image in
  ubuntu:*) distribution=Ubuntu ;;
  debian:*) distribution=Debian ;;
  *) echo "unsupported image: $image" >&2; exit 2 ;;
esac

tag=ansible-role-postfix-test:${image/:/-}
container=
work=$(mktemp -d "${TMPDIR:-/tmp}/postfix-test.XXXXXX")
failures=0

cleanup() {
  local status=$?
  if [ -n "$container" ] && ! docker rm -f "$container" >/dev/null; then
    echo "FAIL: could not remove container $container"
    status=1
  fi
  rm -rf "$work"
  exit "$status"
}
trap cleanup EXIT

check() {
  local name=$1
  shift
  if "$@" >"$work/check" 2>&1; then
    echo "ok: $name"
  else
    echo "FAIL: $name"
    sed 's/^/    /' "$work/check"
    failures=$((failures + 1))
  fi
}

on() { docker exec -i "$container" "$@"; }
equals() { echo "expected '$1', got '$2'"; [ "$1" = "$2" ]; }
matches_not() { ! grep -iE "$1" "$2"; }

play() {
  local status=0
  echo "== $1"
  shift
  ansible-playbook -i "$container," -c community.docker.docker tests/test.yml "$@" >"$work/run" 2>&1 \
    || status=$?
  check 'no deprecation warning' matches_not deprecat "$work/run"
  return "$status"
}

apply() { play "$@" || { cat "$work/run"; echo "FAIL: the playbook run failed"; exit 1; }; }

unchanged() { grep -E 'changed=' "$work/run"; grep -q 'changed=0 ' "$work/run"; }
setting() { equals "$2" "$(on postconf -xh "$1" 2>/dev/null)"; }
state() { equals "$2" "$(on systemctl "$1" postfix || true)"; }
version() { on dpkg-query -W -f "\${Version}" postfix; }
pin() { echo "{\"postfix_apt_pkgs\": [{\"name\": \"postfix\", \"version\": \"$1\"}]}"; }
refused() { [ "$1" -ne 0 ] && grep -F "postfix=$2" "$work/run"; }
pid() { on cat /var/spool/postfix/pid/master.pid 2>/dev/null | tr -d ' ' || true; }
restarted() {
  local now
  now=$(pid)
  echo "process $1 before, '$now' now"
  [ -n "$1" ] && [ -n "$now" ] && [ "$now" != "$1" ] && on postfix status
}
stops() {
  local status
  for _ in {1..20}; do
    status=$(on postfix status 2>&1 || true)
    echo "$status"
    case $status in *'the Postfix mail system is not running'*) return 0 ;; esac
    sleep 1
  done
  return 1
}
address() { docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$container"; }
answers() { on python3 -c 'import smtplib, sys; smtplib.SMTP(sys.argv[1], timeout=20)' "$1"; }
refuses() {
  on python3 -c '
import socket, sys
s = socket.socket()
s.settimeout(20)
sys.exit(s.connect_ex((sys.argv[1], 25)) != 111)' "$1"
}
no_complaints() {
  on sh -c 'postfix check && postconf -n' >"$work/output" 2>&1 || { cat "$work/output"; return 1; }
  matches_not 'will be removed|backwards-compatible' "$work/output"
}
banner() {
  on python3 -c '
import smtplib, sys
s = smtplib.SMTP(timeout=20)
banner = s.connect("127.0.0.1")[1].decode()
print(banner)
sys.exit(not banner.endswith("(" + sys.argv[1] + ")"))' "$distribution"
}
starttls() {
  on python3 -c '
import smtplib, ssl
s = smtplib.SMTP("127.0.0.1", timeout=20)
s.starttls(context=ssl._create_unverified_context())
print(s.ehlo())'
}

docker build -q -t "$tag" --build-arg "IMAGE=$image" tests >/dev/null
container=$(docker create --hostname mail.example.com --privileged --cgroupns private \
  --tmpfs /run --tmpfs /tmp "$tag")
docker start "$container" >/dev/null
for _ in {1..60}; do
  case $(on systemctl is-system-running 2>/dev/null || true) in running | degraded) break ;; esac
  sleep 1
done

apply 'defaults on a new system'
check 'Postfix is active' state is-active active
check 'Postfix starts at boot' state is-enabled enabled
check 'Postfix runs' on postfix status
check "the banner names $distribution" banner
check 'STARTTLS works' starttls
check 'compatibility_level is 3.6' setting compatibility_level 3.6
check 'outgoing mail uses TLS when offered' setting smtp_tls_security_level may
check 'incoming mail is offered TLS' setting smtpd_tls_security_level may
check 'no mail is relayed for subdomains' setting relay_domains ''
check 'Postfix has no complaints' no_complaints
check 'port 25 answers on the network' answers "$(address)"
installed=$(version)

apply 'defaults again'
check 'nothing changed' unchanged

loopback='"postfix_main_config": ["compatibility_level = 3.6", "inet_interfaces = loopback-only"]'
apply 'loopback only' -e "{$loopback}"
check 'port 25 answers on loopback' answers 127.0.0.1
check 'port 25 is closed on the network' refuses "$(address)"

before=$(pid)
apply 'another mailname' -e "{$loopback, \"postfix_mailname\": \"other.example.com\"}"
check '/etc/mailname has the name' equals other.example.com "$(on cat /etc/mailname)"
check 'Postfix restarted' restarted "$before"

before=$(pid)
apply 'the old handler name' \
  -e "{$loopback, \"postfix_mailname\": \"other.example.com\", \"notify_old_name\": true}"
check 'Postfix restarted' restarted "$before"

apply 'stopped, configuration only' --tags configuration \
  -e "{${loopback/loopback-only/all}, \"postfix_mailname\": \"other.example.com\"}" \
  -e postfix_service_state=stopped
check 'Postfix is inactive' state is-active inactive
check 'Postfix does not run' stops

on env DEBIAN_FRONTEND=noninteractive apt-get purge -y postfix >/dev/null 2>&1
status=0
play 'Postfix pinned to a version that does not exist' -e "$(pin 0.0)" || status=$?
check 'the run refuses that version' refused "$status" 0.0
apply "Postfix pinned to $installed" -e "$(pin "$installed")"
check 'that version is installed' equals "$installed" "$(version)"
check 'Postfix runs' on postfix status

apply 'the pinned version again' -e "$(pin "$installed")"
check 'nothing changed' unchanged

echo "$image: $failures failed"
[ "$failures" -eq 0 ]
