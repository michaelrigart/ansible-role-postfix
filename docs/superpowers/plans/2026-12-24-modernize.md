# Modernize the Postfix role: implementation plan

> **For agentic workers:** the line's own session runs this plan task by task (the tasks are small
> and coupled). Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** completed in [the pull request of `feat/modernize`](https://github.com/michaelrigart/ansible-role-postfix/pulls?q=head:feat/modernize). Do not run it again.

**Goal:** the role works on ansible 14.2 / core 2.21, is correct on Ubuntu 24.04 and Debian 13, and
CI proves both on every PR.

**Architecture:** first the role parses and lints with its behaviour unchanged. Then a real run in a
systemd container shows what is still wrong, and the defaults and the handler are fixed against it.
CI runs the same two checks.

**Tech stack:** Ansible, Bash, Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-design.md`. Read it first; this plan does not
repeat its reasons.

## Global constraints

- Every public variable keeps its name and shape: `postfix_apt_pkgs`, `postfix_pkg_state`,
  `postfix_service_state`, `postfix_service_enabled`, `postfix_main_config`, `postfix_mailname`.
- The role uses `ansible.builtin` modules only. The tags `package`, `configuration` and `service`
  keep working.
- CI pins: ansible 14.2.0, ansible-core 2.21.7, ansible-lint 26.11.1, cryptography 50.0.2,
  actions/checkout v7.0.1 (`3d3c42e5aac5ba805825da76410c181273ba90b1`), actions/setup-python v7.1.0
  (`6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`). Nothing else.
- No comments that explain the code, no license headers. Commit messages are imperative and name no
  tool as author.
- `tests/run.sh` needs the Docker socket, so on this machine it runs outside the sandbox.

## Review focus

Inputs the spec implies that its own list of checks does not exercise. Each has a check in Task 2.

1. A playbook that still notifies `restart_postfix`: Postfix restarts.
2. `postfix_mailname` set by the user: `/etc/mailname` holds exactly that name.
3. A server where the package already started Postfix with the packaged `main.cf`, as on a real
   machine: the first run still ends with the role's settings in effect.
4. `postfix_service_enabled`: Postfix is enabled at boot after a default run.

## Files

| File | Responsibility |
|---|---|
| `tasks/main.yml`, `tasks/package.yml`, `tasks/configuration.yml` | current syntax, same tasks |
| `handlers/main.yml` | restart, or the requested state when that is not `started` |
| `defaults/main.yml`, `templates/mailname.j2` | current values and facts |
| `meta/main.yml` | current Galaxy metadata |
| `.ansible-lint` | `profile: production` |
| `tests/test.yml` | applies the role of its own checkout |
| `tests/requirements.txt` | the four Python pins |
| `tests/Dockerfile`, `tests/run.sh` | the real run |
| `.github/workflows/ci.yml` | both checks on every PR |
| `README.md` | variables, changes, how to run the tests |

---

### Task 1: The role parses and lints

**Depends on:** nothing.

**Files:** modify `tasks/*.yml`, `handlers/main.yml`, `defaults/main.yml`, `templates/mailname.j2`,
`meta/main.yml`, `tests/test.yml`; create `.ansible-lint`, `tests/requirements.txt`.

**Produces:** the handler `Restart Postfix` with `listen: restart_postfix`; `tests/test.yml`, a play
on `hosts: all` with `become: true`.

- [x] **Step 1:** write `tests/requirements.txt` with the four `==` pins and `.ansible-lint` with
  `profile: production`. Install the pins in a fresh Python 3.13 environment outside the repository.
- [x] **Step 2:** change `tests/test.yml` to a named play whose only role is
  `role: "{{ playbook_dir | dirname }}"`, so that the next step tests this checkout.
- [x] **Step 3:** run both checks and see them fail.
  - `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` exits 1: `include` removed.
  - `ansible-lint --strict` exits 2 with violations.
- [x] **Step 4:** bring the YAML up to date, behaviour unchanged:
  - `import_tasks` for both includes, each named and tagged as now; `ansible.builtin.` names;
    `loop`; `true`/`false`; `mode: "0644"`; task names with a capital.
  - `state: present` for the pinned package task and as the default of `postfix_pkg_state`.
  - `ansible_facts['fqdn']` and `ansible_facts['hostname']` in the defaults and in `mailname.j2`.
  - The handler is renamed and gets `listen`; its `state` stays `postfix_service_state` until
    Task 2.
  - `meta/main.yml` as the spec's Metadata paragraph says.
- [x] **Step 5:** run both checks again. Both exit 0, and neither output matches `deprecat`
  (case-insensitive).
- [x] **Step 6:** commit: "Update the role to current Ansible syntax".

### Task 2: The role is correct on both systems

**Depends on:** Task 1 (its handler and `tests/test.yml`).

**Files:** create `tests/Dockerfile`, `tests/run.sh` (executable); modify `tests/test.yml`,
`handlers/main.yml`, `defaults/main.yml`, `README.md`.

**Produces:** `tests/run.sh <image>`: exit 0 when every check passes, else 1. It runs all checks and
prints `ok: <check>` or `FAIL: <check>` for each, so one run shows everything that is wrong.

- [x] **Step 1:** write `tests/Dockerfile`: `ARG IMAGE`, `FROM ${IMAGE}`; turn off recommended
  packages through apt's configuration; install `systemd systemd-sysv python3 python3-apt sudo`;
  remove `/usr/sbin/policy-rc.d`, so that a package starts its service as on a real machine;
  `CMD ["/sbin/init"]`.
- [x] **Step 2:** give `tests/test.yml` one post-task that always reports a change and notifies
  `restart_postfix`, run only when `notify_old_name` is true (default false).
- [x] **Step 3:** write `tests/run.sh`. It builds the image, starts one privileged container with a
  name of its own and the hostname `mail.example.com`, waits for systemd, and applies
  `tests/test.yml` with `-i <container>, -c community.docker.docker`. A trap removes the container on
  every exit. A failed playbook run ends the script with exit 1. The checks, in this order:

  | Run | Checks after it |
  |---|---|
  | defaults | `systemctl is-active` and `is-enabled` say `active` and `enabled`; `postfix status` succeeds |
  | | the banner on port 25 ends in `(Ubuntu)` or `(Debian)`, matching the image |
  | | Python's `smtplib` completes `starttls()` |
  | | `postconf -h` gives `3.6` for `compatibility_level`, `may` for `smtp_tls_security_level` and for `smtpd_tls_security_level`, nothing for `relay_domains` |
  | | the output of `postfix check` and `postconf -n` holds neither `will be removed` nor `backwards-compatible` |
  | | the container's own address answers on port 25 |
  | defaults again | the recap says `changed=0` |
  | `inet_interfaces = loopback-only`, nothing else changed | port 25 answers on 127.0.0.1 and refuses on the container's own address |
  | the same, plus `postfix_mailname=other.example.com` | `/etc/mailname` is `other.example.com`; the process id in `/var/spool/postfix/pid/master.pid` changed |
  | the same, plus `notify_old_name=true` | that process id changed again |
  | `--tags configuration`, `inet_interfaces = all` and the same mailname, `postfix_service_state=stopped` | `systemctl is-active` says `inactive`; `postfix status` fails |
  | after `apt-get purge postfix`: `postfix_apt_pkgs` with Postfix pinned to the version the first run installed | `dpkg-query` gives exactly that version; `postfix status` succeeds |
  | that run again | the recap says `changed=0` |

  After every run: its combined output does not match `deprecat` (case-insensitive), as in Task 1.
- [x] **Step 4:** run it for both images at the same time and see it fail on the banner (Debian),
  STARTTLS (no `ssl-cert` on Debian), the settings, the removal warning (Debian), the old mode, and
  the three restarts: loopback, mailname and the old handler name. Everything else says `ok`.
- [x] **Step 5:** fix the handler: `state` is `restarted` when `postfix_service_state` is `started`,
  else `postfix_service_state`.
- [x] **Step 6:** fix the defaults: `postfix_apt_pkgs` gains `- name: ssl-cert`; the list gets
  `compatibility_level = 3.6`, `smtpd_tls_security_level = may` in place of `smtpd_use_tls = yes`,
  `smtp_tls_security_level = may`, and the banner `$myhostname ESMTP $mail_name
  ({{ ansible_facts['distribution'] }})`.
- [x] **Step 7:** run it again for both images. Every check says `ok`, exit 0. No container is left
  (`docker ps -a`).
- [x] **Step 8:** update `README.md`: requirements (ansible-core 2.21, which ansible 14
  contains; Ubuntu 24.04 or Debian 13); correct allowed values (`present`, `latest`; `true`,
  `false`); `postfix_mailname`; a section with every row of the spec's table of changes and what
  level 3.6 changes; how to run the tests.
- [x] **Step 9:** both checks of Task 1 still pass. Commit the tests, the fixes and the README
  together: "Restart Postfix on changes and correct the defaults". Search with `git log -S` for the
  commit that brought in the handler and add it as the `Bug-introduced-by:` trailer.

### Task 3: CI on every PR

**Depends on:** Tasks 1 and 2 (`tests/requirements.txt`, `tests/run.sh`).

**Files:** create `.github/workflows/ci.yml`.

- [x] **Step 1:** write the workflow: `on: pull_request`; `permissions: contents: read`; both jobs on
  `ubuntu-24.04` with a time limit, checkout without stored credentials, Python 3.13 and
  `pip install -r tests/requirements.txt`; the actions pinned to the commits above with the version
  as a trailing comment.
  - `lint`: the syntax check and `ansible-lint --strict`, their output also written to a file in
    `$RUNNER_TEMP`; the step fails when either command fails or that file matches `deprecat`.
  - `converge`: `tests/run.sh ${{ matrix.image }}` for `ubuntu:24.04` and `debian:13`, with
    `fail-fast: false`.
- [x] **Step 2:** run the `lint` step's script locally with `RUNNER_TEMP` set: exit 0. Add a
  `deprecated` line to its output file by hand and see the same script's last command exit 1.
- [x] **Step 3:** `ansible-lint --strict` still passes with the workflow in place. Commit: "Run the
  checks on every pull request".

### Finish

- [x] Set the spec's status to `Implemented` and tick this plan's steps, citing the pull request by
  its branch: `https://github.com/michaelrigart/ansible-role-postfix/pulls?q=head:feat/modernize`.
  This is the last commit, so everything below runs on the revision that merges.
- [x] The full suite on that commit: both checks of Task 1, and `tests/run.sh` for both images.
- [x] A whole-branch review and the pre-merge review. A fix is a new commit, and then the suite and
  the pre-merge review run again on it.
- [x] Push `feat/modernize` by name, open the PR against `master`, and see its CI turn green. That
  covers done-when 3. A CI fix goes through the suite and the pre-merge review again too.
