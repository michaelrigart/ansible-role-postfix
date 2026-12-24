Ansible Postfix Role
====================

An ansible role for installing and configuring Postfix.

Requirements
------------

- ansible-core 2.21 or later, which ansible 14 contains
- Ubuntu 24.04 or Debian 13 on the server

Role Variables
--------------

```yaml
postfix_apt_pkgs: list of packages to install; each has a name and, optionally, a version
postfix_pkg_state: indicates the package state; Allowed setting: present, latest
postfix_service_state: indicates the service state; Allowed setting: started, stopped
postfix_service_enabled: indicates if service needs to be enabled on boot; Allowed settings: true, false
postfix_main_config: list that holds the full postfix main configuration
postfix_mailname: the name in /etc/mailname; the server's fully qualified name if not set
```

View the default vars - defaults/main.yml - for a more detailed example.

Example Playbook
-------------------------

```yaml
- hosts: servers
  roles:
     - { role: MichaelRigart.postfix, become: true }
```

Upgrading
---------

This version changes some behaviour and defaults:

- A changed configuration or package now restarts a running Postfix. Before, a change such as
  `inet_interfaces = loopback-only` was written but did not take effect until the next restart. A
  setting that was changed earlier without a restart takes effect at the next change.
- `postfix_pkg_state` is `present` by default. Ansible no longer accepts `installed`.
- `postfix_apt_pkgs` also installs `ssl-cert`, which holds the default certificate. Debian 13 no
  longer installs it with Postfix in every case.

These changes are in the default `postfix_main_config`. A playbook that sets its own list is not
affected by them. A server on the default list gets a new `main.cf` and one restart.

- `smtpd_tls_security_level = may` replaces `smtpd_use_tls = yes`, which Postfix is going to remove.
  It does the same.
- `smtp_tls_security_level = may` encrypts outgoing mail when the other server supports it.
- The banner names the server's own system instead of always Ubuntu.
- `compatibility_level = 3.6` ends the backwards-compatible mode of Postfix:
  - Mail for a subdomain of the server's own names is no longer accepted. Set `relay_domains` to
    keep accepting it.
  - SMTPUTF8 is on, for mail addresses with non-ASCII characters.
  - Relay rules are checked before recipient rules.
  - Certificate fingerprints use SHA-256 instead of MD5.
  - A service in `master.cf` with `-` in the chroot column no longer runs in a chroot. Write `y`
    there to keep it. The services that the packages set up do not change.
  - The log uses newer words, such as "allowlist".

Tests
-----

`tests/run.sh` applies the role in a container and checks the result. It needs Docker and the
packages in `tests/requirements.txt`:

```sh
pip install -r tests/requirements.txt
ansible-playbook -i tests/inventory tests/test.yml --syntax-check
ansible-lint --strict
tests/run.sh ubuntu:24.04
tests/run.sh debian:13
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
