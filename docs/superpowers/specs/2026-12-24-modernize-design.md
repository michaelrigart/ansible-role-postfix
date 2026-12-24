# Modernize the Postfix role

**Status:** Implemented, in [the pull request of `feat/modernize`](https://github.com/michaelrigart/ansible-role-postfix/pulls?q=head:feat/modernize)
**Sign-off:** Michaël Rigart, 2026-12-24: "I follow your recommendations"
**Branch:** `feat/modernize`, from `origin/master`
**Size:** about 170 lines of non-test code (added plus deleted), one increment. It rests on the
files listed under Design: ten small YAML and Jinja files of 5 to 35 lines, and one workflow.

## Summary

- **Goal:** the role works on ansible 14.2 (core 2.21) and is correct on Ubuntu 24.04 and Debian 13.
- **Done when:** a real run on both systems installs, changes nothing the second time and applies a
  changed setting; syntax check and lint pass without deprecation warnings; CI runs all of it on
  every PR.
- **Bug fixed:** a configuration change now restarts Postfix. Today it does not, so a switch to
  `inet_interfaces = loopback-only` reports success while port 25 stays open on every interface.
- **Your choices (2026-12-24, "I follow your recommendations"):** CI also runs the role for real;
  the default `main.cf` leaves the old compatibility mode and encrypts outgoing mail when the other
  server supports it; the scope and the pinned CI dependencies.
- **New since you answered:** two more pins for CI, `ansible-core` 2.21.7 and `cryptography` 50.0.2.

## Mandate

- **Goal.** The Postfix role works on current Ansible (ansible 14.2, ansible-core 2.21) and is
  correct on Ubuntu 24.04 and Debian 13.
- **Done when.**
  1. `tests/run.sh ubuntu:24.04` and `tests/run.sh debian:13` pass. Each shows the behaviour listed
     under Tests.
  2. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and `ansible-lint --strict`
     exit 0 and print no deprecation warning.
  3. A GitHub Actions workflow runs 1 and 2 on every pull request and is green on this one.
  4. The README names every changed default and behaviour.
- **May touch.** Only this repository, on `feat/modernize`. On this machine also throwaway Docker
  containers and images that the tests create. Not the sibling roles, not `master`, no server.
- **Increments.** One.
- **Dependencies.** None for the role. For CI only, each looked up at its registry and the intended
  package. If a pin fails, a later patch release of the same package, at least seven days old:
  - [ansible](https://pypi.org/project/ansible/14.2.0/) 14.2.0
  - [ansible-core](https://pypi.org/project/ansible-core/2.21.7/) 2.21.7 (already part of ansible;
    pinned so that a run is repeatable)
  - [ansible-lint](https://pypi.org/project/ansible-lint/26.11.1/) 26.11.1
  - [cryptography](https://pypi.org/project/cryptography/50.0.2/) 50.0.2 (already part of
    ansible-core; 51.0.1 makes ansible-core print a deprecation warning on every run)
  - [actions/checkout](https://github.com/actions/checkout/releases/tag/v7.0.1) v7.0.1
  - [actions/setup-python](https://github.com/actions/setup-python/releases/tag/v7.1.0) v7.1.0
  - the Docker images `ubuntu:24.04` and `debian:13`, as test targets
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. A test container does not start systemd on GitHub's runner: I change the container's options.
     Both systems stay in CI. If one cannot run there at all, done-when 3 is not met, and the PR
     and my report say so instead of dropping that system.
  2. Postfix warns about another setting in the default `main.cf`: I replace it with its documented
     equivalent of the same behaviour and add it to the README.
  3. A lint rule can only be met by breaking a public variable: I exempt that one line, with the
     reason.
  4. GitHub Actions turns out to be disabled for the repository: I park enabling it for you, because
     that is a forge setting.

## Findings

Measured on 2026-12-24 with ansible-core 2.21.3, in systemd containers of both systems.

| Finding | Ubuntu 24.04 (Postfix 3.8.6) | Debian 13 (Postfix 3.10.13) |
|---|---|---|
| Role parses (`include:` was removed) | no | no |
| Config change restarts Postfix | no, same master process | no, same master process |
| `smtpd_use_tls` | accepted | warning: support will be removed |
| Default `main.cf` has no `compatibility_level` | warning at every start | warning at every start |
| `ssl-cert`, source of the default certificate | required by `postfix` | only recommended |

- Without `compatibility_level`, Postfix also sets `relay_domains = $mydestination`, so it accepts
  mail for any subdomain of the server's own names. From level 3.6 on, that list is empty.
- The packages of both systems set `smtp_tls_security_level = may`; the role's `main.cf` drops it.
- `ansible-lint` reports 27 violations. Bare `ansible_*` facts are deprecated and stop working in
  core 2.24. Ansible's `apt` module no longer accepts `state: installed`, the role's default.
- `tests/test.yml` names the role as `../../ansible-role-postfix`. In a worktree that is the main
  checkout, so the test reads other code than the branch.

## Design

**Tasks.** `import_tasks` replaces `include`, so the tags `package`, `configuration` and `service`
keep working. Module names are fully qualified, `loop` replaces `with_items`, modes are quoted
strings, and facts are read from `ansible_facts`. The task for packages with a `version` has its own
hardcoded `state: installed`, which becomes `present` too.

**Handler.** It becomes `Restart Postfix`, with `listen: restart_postfix` so that a playbook that
notifies the old name still works. It restarts Postfix when `postfix_service_state` is `started`,
and otherwise applies that state as it does today, so `stopped` still stops Postfix in a run that
covers only the `configuration` tag.

**Metadata.** `galaxy_tags` replaces `categories`, `min_ansible_version` is `"2.21"`, and the
platforms are the tested ones: Ubuntu `noble` and Debian `trixie`.

**Test playbook.** `tests/test.yml` names the role as `{{ playbook_dir | dirname }}`, which is
always the checkout the file is in.

### Changed defaults and behaviour

Every public variable keeps its name and shape. The README lists these changes:

| Change | Why |
|---|---|
| A configuration or package change restarts a running Postfix | the bug above |
| `postfix_pkg_state`: `installed` becomes `present` | Ansible no longer accepts `installed` |
| `postfix_apt_pkgs` gains `ssl-cert` | Debian 13 no longer requires it |
| `smtpd_use_tls = yes` becomes `smtpd_tls_security_level = may` | removal warning; same behaviour |
| The banner names the system instead of always "Ubuntu" | wrong on Debian |
| `compatibility_level = 3.6` is added | ends the old mode and its relaying for subdomains |
| `smtp_tls_security_level = may` is added | encrypts outgoing mail when the other side can |

The last four are in the default `postfix_main_config`. A server that sets its own list is not
affected by them. A server on the defaults gets a new `main.cf` and one restart at its next run.

Level 3.6 is the one Postfix itself names in its warning on both systems. Compared with the old
mode, it also turns on SMTPUTF8 (mail addresses with non-ASCII characters), checks relay rules
before recipient rules, uses SHA-256 instead of MD5 for certificate fingerprints, and uses newer
words in its log. The README lists these too, and documents `postfix_mailname`, which the role
already reads.

### Tests

`tests/run.sh <image>` builds a small image (systemd, Python, sudo) from `tests/Dockerfile`, starts
it, applies `tests/test.yml` through Ansible's Docker connection and removes its container at the
end, also after a failure. The image turns off recommended packages, so a missing `ssl-cert` shows.
It needs a local Docker and the packages in `tests/requirements.txt`. It fails unless:

1. **First run:** Postfix is active, its banner names the right system, and an SMTP client completes
   STARTTLS.
2. **Settings in effect:** `compatibility_level` is `3.6`, `smtp_tls_security_level` is `may` and
   `relay_domains` is empty. `postfix check` and `postconf -n` report neither a removed setting nor
   the old mode.
3. **Second run:** `changed=0`, and again `changed=0` with `postfix_apt_pkgs` pinned to the
   installed Postfix `version`.
4. **Changed setting:** with `inet_interfaces = loopback-only`, port 25 listens on loopback only.
5. **Stopped service:** from a running Postfix, a run of only the `configuration` tag with a changed
   setting and `postfix_service_state: stopped` leaves Postfix stopped.
6. **Output:** no run prints a deprecation warning.

Check 4 fails on today's handler; it is written and seen failing before the fix.

### CI

`.github/workflows/ci.yml` runs on `pull_request` with read-only permissions, on `ubuntu-24.04`:

- `lint`: the syntax check and `ansible-lint --strict`. Either fails on a deprecation warning.
- `converge`: `tests/run.sh`, once for each image.

The Python packages come from `tests/requirements.txt`, and the actions are pinned to the full
commit of their release. `.ansible-lint` sets the `production` profile, so a local run equals CI.

## Rejected alternatives

- **Molecule** for the tests: a further dependency and more files for what one short script does.
- **Lint only in CI:** it cannot catch the restart bug or a warning from Postfix.
- **Running the role on the GitHub runner itself:** covers Ubuntu only, not Debian 13.
- **A symlink to the role under `tests/roles/`:** ansible-lint follows it without end.
- **Reload instead of restart:** Postfix applies `inet_interfaces` only after a restart.
- **Taking over the packaged `main.cf` completely:** changes more defaults than a current system
  needs.
- **Accepting `installed` as an alias of `present`:** keeps a value alive that Ansible dropped.

## Risks

- **A restart where there was none.** A server that changed its settings without a restart gets them
  applied at the next change. That is the intent; the README says so.
- **Mail to a subdomain of the server's own name** is refused on default settings once the old mode
  ends. Anyone who relies on it sets `relay_domains`.
- **SMTPUTF8 turned on** could affect clients that send non-ASCII addresses without asking for it.
  Measured at level 3.6 on both systems: such a recipient is accepted.
- **systemd in a container** can behave differently on GitHub's runner than here (expected
  decision 1).
