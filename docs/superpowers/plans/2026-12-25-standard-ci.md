# Standard CI for the Postfix role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the Postfix role runs the standard CI and is ready to publish on Ansible Galaxy from a tag.

**Spec:** [`2026-12-25-standard-ci-design.md`][spec] in `michaelrigart/ansible-role-aliases`, as signed in
`609a894b6ab9e0be755699931f11b58093425dab`; this is the Postfix role of step 4

[spec]: https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md

**Status:** In progress

## What is special here

- `tests/run.sh <image>` already runs on the host, builds a systemd container from `tests/Dockerfile` and
  does every check through `docker exec`. Nothing has to run inside the container by itself, so there is no
  `tests/cases.sh`. All its cases stay.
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
- Nothing in this plan pushes a tag or reads the Galaxy key.

## Review focus

1. A check of today's workflow that no longer runs, or runs on fewer systems (Old and new).
2. A failed check in the container: `run.sh` exits non-zero and removes its container (Task 2).
3. Two runs of `run.sh` on one machine: their containers do not get the same name (Task 2).

## Task 1: The shared files

**Depends on:** nothing

**Files:** replace `.github/workflows/ci.yml` and `.ansible-lint`; create `tests/lint.sh`; modify
`tests/requirements.txt`

- [ ] **Step 1:** Copy the three files from `origin/feat/standard-ci` of aliases, or from its `main` once
  that has merged. For each,
  `git ls-files -s` shows the mode and id that `git ls-tree` shows there.
- [ ] **Step 2:** Set `ansible==14.7.0` in `tests/requirements.txt`. The other three pins stay.
- [ ] **Step 3:** `tests/lint.sh` exits 0 with `Profile 'production' was required, and it passed`. Then,
  with a stand-in `ansible-lint` first on the `PATH` that exits 0, so that only the syntax check can fail:
  exit 0 as it is, and non-zero with a second playbook `tests/broken.yml` that has an unknown play key.
  Remove both.
- [ ] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 2: The role's tests

**Depends on:** Task 1 (`tests/requirements.txt`)

**Files:** modify `tests/run.sh`

- [ ] **Step 1:** Give the container the name `postfix-test-<image>-<process id>`, with `-` for the `:` of
  the image, so that it can be recognised on a shared machine.
- [ ] **Step 2:** Run it for `ubuntu:24.04` and `debian:13`, one after the other: each ends with
  `0 failed` and exit 0.
- [ ] **Step 3:** Expect `compatibility_level` 3.5 instead of 3.6: `run.sh` prints
  `FAIL: compatibility_level is 3.6`, ends with `1 failed`, exits 1 and leaves no container behind.
  Restore it. Without an argument: usage, non-zero.
- [ ] **Step 4:** Commit: `Name the test container after the role`

## Task 3: README

**Depends on:** Task 1 (`tests/lint.sh`)

**Files:** modify `README.md`

- [ ] **Step 1:** Use `michaelrigart.postfix` in the example, and `tests/lint.sh` in place of the two
  separate lint commands under Tests.
- [ ] **Step 2:** `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`. Galaxy's importer
  0.4.45, in scratch, loads the role: name `postfix`, namespace `michaelrigart`, no error.
- [ ] **Step 3:** Commit: `Use the lower-case Galaxy name in the README`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and Codex's approval

- [ ] **Step 1:** Right before the review, compare the three files with aliases again.
- [ ] **Step 2:** Push the branch and open the PR, with the table below and a link to the spec. `lint`,
  both `role` jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 3:** Keep the PR on hold until aliases `v1.0.0` is published and the three files equal those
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
