# Security

Wakebook runs a small service as root, so security reports matter.

**Please do not open a public issue for a security problem.** Use [Report a vulnerability](https://github.com/desmondkr/wakebook/security/advisories/new) instead. Only the maintainer can read it.

Helpful details: the Wakebook version, the macOS version and the steps to reproduce the problem. Please leave out passwords and personal data.

Only the latest version receives fixes. This is a spare-time project, so there is no guaranteed response time.

## What runs with admin rights

- The background service `/Library/PrivilegedHelperTools/wakebook`, owned by root.
- A sudo rule in `/etc/sudoers.d/wakebook`. It lets the user who installed Wakebook change its settings without a password, and nothing else.

The service opens no network ports and sends no data.
