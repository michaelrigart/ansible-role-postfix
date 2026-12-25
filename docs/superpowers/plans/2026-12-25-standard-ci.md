# Standard CI for the Postfix role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the Postfix role runs the standard CI and is ready to publish on Ansible Galaxy from a tag.

**Spec:** [`2026-12-25-standard-ci-design.md`][spec] in `michaelrigart/ansible-role-aliases`, as signed in
`609a894b6ab9e0be755699931f11b58093425dab`; this is the Postfix role of step 4

[spec]: https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md

**Status:** Implemented in [the pull request of `feat/standard-ci`](https://github.com/michaelrigart/ansible-role-postfix/pulls?q=head:feat/standard-ci);
Task 3 runs on that pull request

## What is special here

- `tests/run.sh <image>` already runs on the host, builds a systemd container from `tests/Dockerfile` and
  does every check through `docker exec`. That is the contract already, so there is no `tests/cases.sh`. All
  its cases stay.
- One check in it was unreliable on Ubuntu 24.04 and failed once on the pull request. There
  `postfix.service` is a wrapper, and stopping it returns before the instance `postfix@-` has stopped. The
  check now waits up to 20 seconds, and still fails when Postfix keeps running.
- The playbook reaches the container through `community.docker`, so `tests/requirements.txt` keeps
  `ansible`, now 14.7.0.
- `tests/test.yml` is the only YAML file in `tests/` and is a playbook: nothing moves.
- `meta/main.yml` already has `namespace: michaelrigart`: it does not change.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` equal those of aliases byte for byte,
  file mode included. No difference is allowed for this role.
- Pins, exactly: `ansible==14.7.0`, `ansible-core==2.21.7`, `ansible-lint==26.11.1`,
  `cryptography==50.0.2`. No other dependency.
- `tasks`, `handlers`, `templates` and `defaults` do not change.
- The role tests run in GitHub's CI on the pull request, not locally. Locally only the checks without a
  container run.
- Nothing in this plan pushes a tag or reads the Galaxy key.

## Review focus

1. A check of today's workflow that no longer runs, or runs on fewer systems (Old and new).
2. A failed check in the container turns both `role` jobs and `ci` red (Task 3).

## Task 1: The shared files

**Depends on:** nothing

**Files:** replace `.github/workflows/ci.yml` and `.ansible-lint`; create `tests/lint.sh`; modify
`tests/requirements.txt`

- [x] **Step 1:** Copy the three files from `origin/feat/standard-ci` of aliases, or from its `main` once
  that has merged. For each, `git ls-files -s` shows the mode and id that `git ls-tree` shows there.
- [x] **Step 2:** Set `ansible==14.7.0` in `tests/requirements.txt`. The other three pins stay.
- [x] **Step 3:** `tests/lint.sh` exits 0 with `Profile 'production' was required, and it passed`. Then,
  with a stand-in `ansible-lint` first on the `PATH` that exits 0, so that only the syntax check can fail:
  exit 0 as it is, and non-zero with a second playbook `tests/broken.yml` that has an unknown play key.
  Remove both.
- [x] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 2: README

**Depends on:** Task 1 (`tests/lint.sh`)

**Files:** modify `README.md`

- [x] **Step 1:** Use `michaelrigart.postfix` in the example, and `tests/lint.sh` in place of the two
  separate lint commands under Tests.
- [x] **Step 2:** `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`. Galaxy's importer
  0.4.45, in scratch, loads the role: name `postfix`, namespace `michaelrigart`, no error.
- [x] **Step 3:** Commit: `Use the lower-case Galaxy name in the README`

## Task 3: On GitHub

**Depends on:** Tasks 1 and 2, the final review and Codex's approval

- [ ] **Step 1:** Right before the review, compare the three files with aliases again.
- [ ] **Step 2:** Push the branch and open the PR, with the table below and a link to the spec. `lint`,
  both `role` jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 3:** Push one commit that expects `compatibility_level` 3.5 instead of 3.6 in `tests/run.sh`.
  Both `role` jobs print `FAIL: compatibility_level is 3.6` and end with `1 failed`, and `ci` turns red,
  not skipped. Then put the branch back on the reviewed head with `--force-with-lease`, and wait for green.
- [ ] **Step 4:** Keep the PR on hold until aliases `v1.0.0` is published and the three files equal those
  on the `main` of aliases.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint --strict`, profile `production` | `tests/lint.sh`; `strict` is now in `.ansible-lint` |
| No deprecation warning in either | `tests/lint.sh` |
| `tests/run.sh ubuntu:24.04`, all cases | the same, job `role (ubuntu:24.04)` |
| `tests/run.sh debian:13`, all cases | the same, job `role (debian:13)` |
| No deprecation warning in any run of the role | the same, in `tests/run.sh` |
| On pull requests | the same, and on pushes to `main` and version tags |
