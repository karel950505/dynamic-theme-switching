# Security

## Supported versions

The latest release on the default branch is supported. Older releases are not
receiving security updates.

## Reporting

Please use GitHub Security Advisories ("Report a vulnerability") for security
issues. Do not publish vulnerability details publicly until a fix is available.

## Privileged component

`root-helper/wallpaper-lock-sync-sddm` runs via `pkexec` and writes SDDM
configuration under `/etc/sddm.conf.d/`. Review it before installation.
No credentials, tokens or secrets are stored in this repository.
