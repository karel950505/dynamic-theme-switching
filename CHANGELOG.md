# Changelog

## [Unreleased]

### Added
- Tray `Switch theme` menu with one submenu per family and Light/Dark entries (Alt for MacWhiteSur).
- `theme-toggle list --json` for the tray menu.
- Automatic discovery of saved Konsave profiles (`<Family>-Light`, `-Dark`, `-Alt`) in `theme-toggle list`, `apply` and the tray menu. Profiles need a valid `conf.yaml` and an installed Global Theme.

### Removed
- DIY bar scripts, Latte layout install step and their docs. The tray menu replaces them; Latte is no longer needed.

## [1.0.0] - 2026-12-07

### Added
- Initial public release: theme switching stack for KDE Plasma 5.
- DIYS bar menu, system tray, schedule, Global Theme watcher, wallpaper/lock/SDDM/splash sync.
- QML patches for KCM and wallpaper reload.
- Dynamic splash template with neutral sample images.
- CI, Dependabot, LICENSE, SECURITY, and publication hygiene.

### Security
- Hardened root helper: validate SDDM theme from config; reject symlink-containing cursor themes before root publication.
- Removed active hardcoded `/home/karel` paths; autostart uses `$HOME`.
