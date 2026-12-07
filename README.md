# dynamic-theme-switching

![CI](https://github.com/karel950505/dynamic-theme-switching/actions/workflows/ci.yml/badge.svg)

A complete, user-level KDE Plasma theme switching stack: light/dark pairs for six
macOS-style theme families, a Latte "Do It Yourself Bar" menu, a system tray,
an optional schedule, System Settings integration, and wallpaper-driven lock
screen / SDDM / splash generation.

This repository contains **all custom code and patches** (scripts, wrappers,
root helper, systemd units, QML patches, splash template, example configs).
Large upstream visual assets are documented in [`assets/MANIFEST.md`](assets/MANIFEST.md)
and are deliberately **not versioned**. The `splash/` template includes neutral
sample images only; `wallpaper-lock-sync splash` regenerates the package from the
current wallpaper at runtime.

---
## 1. Architecture at a glance

```
                    ┌──────────────────────┐
   Latte DIY bar ──▶│ interactive-theme_   │  builds a menu string, sends it
   (startup script) │ swicher_...applet    │  over DBus to org.kde.plasma.doityourselfbar
                    └──────────┬───────────┘
                               ▼
                    ┌──────────────────────┐
                    │ change_konsave_and_  │  -t FAMILY -m Light|Dark|Alt
                    │ sddm_theme           │
                    └──────────┬───────────┘
                               ▼
   tray ───────────────▶ ┌──────────────────────┐
   (PyQt5)  toggle/set   │      theme-toggle    │◀── schedule timer
                         │      switch()        │    (systemd user)
                         └──────────┬───────────┘
                                    │
   System Settings ──▶ kdeglobals   │  applies: Konsave visual entries,
   (Global Theme)      [KDE]        │  look-and-feel, cursor, KWin decoration,
                      LookAndFeel-  │  GTK/Qt live, wallpaper, qpdfview,
                      Package       │  lock/SDDM/splash mode
                             │        │
                             ▼        │
              theme-toggle-kcm-watch│
              (systemd .path)       │
                 ├─ resolve-lf      │
                 └─ apply-lf ───────┘

   Wallpaper file change ──▶ wallpaper-lock-sync.path ──▶ wallpaper-lock-sync sync
                                         └─ pkexec ──▶ wallpaper-lock-sync-sddm (root)
                                                        SDDM theme + background + cursor
                                         └─ regenerates org.karel.wallpaperlocksync.splash
```

Everything that changes a theme converges on `switch()` in `bin/theme-toggle`.
That is why applying a Global Theme in System Settings now behaves exactly like
picking the same theme in the DIY bar.

---
## 2. Entry points in detail

### 2.1 DIY bar (`diys/`)

`diys/interactive-theme_swithcher_to_use_with_diys_applet` is installed to
`/usr/bin/`. Latte's `org.kde.plasma.doityourselfbar` runs it with `ID` and
`VIEW` arguments (see `configs/latte-diys-applet.snippet`). The script emits a
pipe-delimited menu with `qdbus`:

```
qdbus org.kde.plasma.doityourselfbar /id_$ID \
      org.kde.plasma.doityourselfbar.pass "$DATA"
```

Each menu leaf calls:

```
change_konsave_and_sddm_theme -t MacSonoma -m Light
```

Families: `MacWhiteSur` (Light/Alt/Dark), `MacMonterey`, `MacVentura`,
`MacSonoma`, `MacTahoe`, `MacGoldenGate` (Light/Dark).

`diys/change_konsave_and_sddm_theme` (installed byte-identical to
`/usr/bin/change_konsave_and_sddm_theme`) is a thin compatibility wrapper:
it parses `-t/-m/-k` and `exec`s `~/.local/bin/theme-toggle apply FAMILY MODE`.
The original pre-refactor script is preserved in `legacy/`.

### 2.2 Tray (`bin/theme-toggle-tray`)

PyQt5 system tray, autostarted by `autostart/theme-toggle-tray.desktop`.
It displays `theme-toggle status --short`, offers light/dark toggle, schedule
editor and wallpaper-sync controls, and launches `theme-toggle toggle`,
`theme-toggle set`, `theme-toggle schedule ...` and `wallpaper-lock-sync`.

### 2.3 Schedule (`systemd-user/theme-toggle-schedule.*`)

`theme-toggle schedule set --light 06:00 --dark 18:00 --enable` writes
`~/.config/theme-toggle/schedule.conf` and installs the user timer. The timer
runs `theme-toggle schedule apply`, which picks the variant for the current
time and calls the same `switch()`. The timer is installed but **not enabled**
by `install.sh`; enable it explicitly when wanted.

### 2.4 System Settings / Global Theme (`bin/theme-toggle-kcm-watch`)

The Global Theme KCM calls `kcm.save()`, which writes
`[KDE] LookAndFeelPackage` in `~/.config/kdeglobals`. QML cannot spawn a
process, so the bridge is a systemd user path unit:

```
~/.config/kdeglobals written
  → theme-toggle-kcm-watch.path
  → theme-toggle-kcm-watch
       read LookAndFeelPackage
       compare with ~/.local/state/theme-toggle/applied-lf
       if equal: exit (already fully applied)
       try theme-toggle's toggle.lock; if busy: exit (a switch owns it)
       theme-toggle resolve-lf <id>     supported? else stamp + skip
       theme-toggle apply-lf <id> --no-notify
       stamp applied-lf
```

`patches/kcm-lookandfeel-main-qml.patch` hides the stock Breeze themes so only
your custom Global Themes are offered; the other KCM patches do the same for
colors, desktop themes, window decorations, Plymouth and splash screens.

### 2.5 Wallpaper, lock screen, SDDM and splash (`bin/wallpaper-lock-sync`)

`systemd-user/wallpaper-lock-sync.path` watches
`plasma-org.kde.plasma.desktop-appletsrc`; the timer re-checks periodically.
`wallpaper-lock-sync` resolves the active desktop wallpaper through the Plasma
DBus API, then mirrors it to `kscreenlockerrc`, the SDDM theme background and
the generated splash package.

Two surface modes are stored in
`~/.local/state/wallpaper-lock-sync/surfaces-mode`:

* `synced` — lock, SDDM and splash follow the desktop wallpaper.
* `theme` — they show the applied theme's own images; `theme-toggle` sets this
  when it applies a theme with its own splash. A manual wallpaper change resumes
  `synced`.

Root work is delegated via `pkexec` to `root-helper/wallpaper-lock-sync-sddm`
(installed to `/usr/local/libexec/wallpaper-lock-sync-sddm`). The helper
validates theme and cursor names, requires the source image to be inside the
calling user's home, copies it to `/var/cache/wallpaper-lock-sync/`, writes the
chosen theme's `theme.conf.user`, and sets `Current` and `CursorTheme` in
`/etc/sddm.conf.d/kde_settings.conf`. No sudoers entry or custom Polkit action
is required; `pkexec` handles authorization.

---
## 3. The switch pipeline (`bin/theme-toggle`)

Supported pairs (from `FAMILIES` in `bin/theme-toggle`):

| Family | Light LF / Dark LF | Konsave profiles | Color schemes |
| --- | --- | --- | --- |
| MacVentura | `com.github.vinceliuice.MacVentura-Light` / `-Dark` | `MacVentura-Light` / `-Dark` | `MacVenturaLight` / `MacVenturaDark` |
| MacSonoma | `com.github.vinceliuice.MacSonoma-Light` / `-Dark` | `MacSonoma-Light` / `-Dark` | `MacSonomaLight` / `MacSonomaDark` |
| MacTahoe | `com.github.vinceliuice.MacTahoe-Light` / `-Dark` | `MacTahoe-Light` / `-Dark` | `MacVenturaLight` / `MacVenturaDark` |
| MacGoldenGate | `com.github.vinceliuice.MacGoldenGate-Light` / `-Dark` | `MacGoldenGate-Light` / `-Dark` | `MacVenturaLight` / `MacVenturaDark` |
| MacMonterey | `com.github.vinceliuice.Monterey` / `Monterey-dark` | `MacMonterey-Light` / `-Dark` | `Monterey` / `MontereyDark` |
| MacWhiteSur | `com.github.vinceliuice.WhiteSur` / `WhiteSur-dark` | `MacWhiteSur-Light` / `-Dark` | `WhiteSur` / `WhiteSurDark` |

`WhiteSur Alt` is a special light variant with LF ID
`com.github.vinceliuice.whitesur-alt` and profile `MacWhiteSur-Alt`; it has no
light/dark pair and is skipped by the watcher.

For every switch the following happens, in order:

1. Acquire `~/.local/state/theme-toggle/toggle.lock` with `flock` (only one
   switch at a time).
2. Resolve current and target theme; verify the Global Theme package exists.
3. Create a timestamped backup under `~/.local/state/theme-toggle/backups/`,
   with a manifest of hashes and previous values; update `last-backup`.
4. Copy only the **visual** entries of the matching Konsave profile
   (`gtk-2.0`, `gtk-3.0`, `gtk-4.0`, `gtkrc`, `gtkrc-2.0`, `Kvantum`,
   `breezerc`, `oxygenrc`, `lightlyrc`). Sessions, shortcuts, applications and
   panel state are never touched (`PROTECTED`).
5. Apply the Global Theme with `plasma-apply-lookandfeel --apply <id>`, pin the
   cursor (`plasma-apply-cursortheme` + `kcminputrc`), and persist the desktop
   theme from the package's `contents/defaults`.
6. Update the landing-page light/dark tiles (`DefaultLightLookAndFeel` /
   `DefaultDarkLookAndFeel`).
7. Restore the profile's KWin decoration and run `qdbus org.kde.KWin reconfigure`.
8. Select the splash mode, apply the lock-screen image, and choose wallpaper
   behaviour (switch to matching variant, keep package, preserve, or profile
   fallback).
9. Sync GTK/Qt live (`gsettings`, `org.kde.GtkConfig`), re-check the applied
   state, and sync qpdfview's lightness inversion and session database.
10. Start `wallpaper-lock-sync` with the target SDDM theme and cursor when
     surfaces are synced; otherwise hand SDDM the theme's own background.
11. Write `applied-lf` and release the lock. On any failure, restore from the
     newest manifest and re-apply the previous Global Theme.

Commands:

```
theme-toggle status [--short]
theme-toggle toggle [--dry-run] [--no-notify]
theme-toggle set light|dark [--dry-run] [--no-notify]
theme-toggle apply FAMILY Light|Dark|Alt [--keep-wallpaper] [--dry-run] [--no-notify]
theme-toggle apply-lf <global-theme-id> [--keep-wallpaper] [--dry-run] [--no-notify]
theme-toggle resolve-lf <global-theme-id>          # exit 0 if mapped
theme-toggle rollback [--no-notify]
theme-toggle list
theme-toggle schedule status|enable|disable|apply|set --light HH:MM --dark HH:MM [--enable|--disable]
```

`resolve-lf` and `apply-lf` exist so the settings watcher reuses the same
family mapping and the same `switch()` as the DIY bar instead of duplicating
logic.

---
## 4. Splash generation (`splash/`)

`splash/` is the committed template for the user-installed package
`org.karel.wallpaperlocksync.splash` (`Hidden=true`). It contains
`metadata.desktop`, `metadata.json`, `contents/splash/Splash.qml`
(a `PreserveAspectCrop` full-screen `Image` over black), the loading SVGs,
`logo.svg`, generated previews and a sample `background.jpg`.

At runtime `wallpaper-lock-sync splash` regenerates the package from the
current wallpaper: it tries splash assets from several installed themes, writes
the QML/metadata, renders previews with ImageMagick, and selects the splash in
`~/.config/ksplashrc`. The generated `background.jpg` may therefore differ
from the committed sample; that is expected.

---
## 5. Repository map

| Path | What it is / where it runs |
| --- | --- |
| `bin/theme-toggle` | Main orchestrator; user, `~/.local/bin/`. |
| `bin/theme-toggle-kcm-watch` | System Settings bridge; user, `~/.local/bin/`. |
| `bin/theme-toggle-tray` | PyQt5 tray UI; user, `~/.local/bin/`. |
| `bin/wallpaper-lock-sync` | Wallpaper→lock/SDDM/splash sync; user, `~/.local/bin/`. |
| `diys/interactive-theme_swithcher_to_use_with_diys_applet` | Latte DIY menu generator; root, `/usr/bin/`. |
| `diys/change_konsave_and_sddm_theme` | DIY menu → backend wrapper; root, `/usr/bin/`. |
| `root-helper/wallpaper-lock-sync-sddm` | Privileged SDDM helper; root, `/usr/local/libexec/`. |
| `legacy/*.orig`, `legacy/lf-orig/` | Pre-refactor scripts and original LnF defaults; baselines for patches. |
| `patches/kcm-*.patch` | Six System Settings QML overrides (hide stock themes, remap proxy rows). |
| `patches/wallpaper-imagestackview-qml.patch` | Defer wallpaper reload on color-scheme change (`Qt.callLater`). |
| `patches/lookandfeel-*-defaults.patch` | Pin `WhiteSur-cursors` in four Global Theme defaults. |
| `splash/` | Dynamic splash package template. |
| `systemd-user/` | Seven user units (watcher, schedule, sync path/service/timer). |
| `autostart/theme-toggle-tray.desktop` | Tray autostart (KDE only). |
| `configs/` | Example Konsave config, schedule config, Latte applet snippet. |
| `assets/MANIFEST.md` | Where the non-versioned visual assets live and how to obtain them. |
| `install.sh` | Explicit opt-in installer for all of the above. |

Patch targets (apply with `patch -p1 -d <target package root>`):

| Patch | Target directory |
| --- | --- |
| `kcm-colors-main-qml.patch` | `~/.local/share/kpackage/kcms/kcm_colors/` |
| `kcm-desktoptheme-main-qml.patch` | `.../kcm_desktoptheme/` |
| `kcm-kwindecoration-themes-qml.patch` | `.../kcm_kwindecoration/` |
| `kcm-lookandfeel-main-qml.patch` | `.../kcm_lookandfeel/` |
| `kcm-plymouth-main-qml.patch` | `.../kcm_plymouth/` |
| `kcm-splashscreen-main-qml.patch` | `.../kcm_splashscreen/` |
| `wallpaper-imagestackview-qml.patch` | `~/.local/share/plasma/wallpapers/org.kde.image/` and `a2n.blur/` |
| `lookandfeel-*-defaults.patch` | `~/.local/share/plasma/look-and-feel/com.github.vinceliuice.<family>/` |

Hidden stock entries: Breeze Classic / Dark / Light and Spanish names in Colors;
Breeze, Breeze Dark/Light, Air, Oxygen in Desktop Theme; Breeze and Plastik in
Window Decoration; Breeze, Breeze Dark, Breeze Twilight in Global Theme;
Details, Text, Tribar in Plymouth; Breeze in Splash Screen. Each override adds
`KSortFilterProxyModel` and remaps proxy/source rows so selection still works.

---
## 6. Installation

Prerequisites: KDE Plasma 5, `konsave`, `kreadconfig5`/`kwriteconfig5`,
`plasma-apply-lookandfeel`, `plasma-apply-desktoptheme`,
`plasma-apply-cursortheme`, `qdbus`, PyYAML, PyQt5, `patch`, `pkexec`, and a
running `systemctl --user`. Install the visual packages listed in
`assets/MANIFEST.md` first.

```
git clone https://github.com/karel950505/dynamic-theme-switching.git
cd dynamic-theme-switching
./install.sh          # prompts before touching anything
```

`install.sh` copies user scripts to `~/.local/bin`, the DIYS wrappers to
`/usr/bin`, the helper to `/usr/local/libexec` via `sudo`, applies the QML
patches into the user KCM/wallpaper trees, installs the systemd units and
autostart entry, copies the splash template, and installs example configs only
when the real ones are absent. It enables the watcher and wallpaper-sync units;
the schedule timer is left disabled.

To remove: delete the installed files and disable the units
(`systemctl --user disable --now theme-toggle-kcm-watch.path
wallpaper-lock-sync.path wallpaper-lock-sync.service wallpaper-lock-sync.timer`).
No system packages are modified.

---
## 7. Configuration and state

| File | Purpose |
| --- | --- |
| `~/.config/theme-toggle/schedule.conf` | `[schedule] enabled=`, `light=`, `dark=` (example in `configs/`). |
| `~/.config/konsave/conf.yaml` | Konsave storage paths (example in `configs/`). |
| `~/.local/state/theme-toggle/applied-lf` | LF ID whose full pipeline has settled; watcher stamp. |
| `~/.local/state/theme-toggle/toggle.lock` | `flock` held by any switch/rollback. |
| `~/.local/state/theme-toggle/kcm-watch.lock` | Serializes watcher helper runs. |
| `~/.local/state/theme-toggle/tray.lock` | Prevents a second tray instance. |
| `~/.local/state/theme-toggle/last-backup`, `backups/` | Rollback snapshots and pointer. |
| `~/.local/state/theme-toggle/*.log` | Switch and watcher logs (rotated at 120 KB). |
| `~/.local/state/wallpaper-lock-sync/` | `surfaces-mode`, `sddm.last`, `splash.last`, `splash.previous`, `theme-wallpaper`, `sync.log`. |
| `/var/cache/wallpaper-lock-sync/` | Root-owned SDDM background and original theme config snapshots. |

Environment overrides: `XDG_CONFIG_HOME`, `XDG_STATE_HOME`, `XDG_DATA_HOME`,
`THEME_TOGGLE_NO_NOTIFY`, `THEME_TOGGLE_CURSOR`,
`THEME_TOGGLE_SCHEDULE_CONFIG`, `THEME_TOGGLE_SYSTEMD_USER_DIR`,
`THEME_TOGGLE_SYSTEMCTL` (backend); `THEME_TOGGLE` (watcher and wrapper path to
the backend); `WLS_*` variables in `wallpaper-lock-sync` for every state/config
path, SDDM runner/helper and splash package location.

---
## 8. Operations and troubleshooting

```
theme-toggle status                         # current theme, tiles, wallpaper, sync mode
tail -f ~/.local/state/theme-toggle/theme-toggle.log
tail -f ~/.local/state/theme-toggle/kcm-watch.log
systemctl --user status theme-toggle-kcm-watch.path
systemctl --user status wallpaper-lock-sync.path wallpaper-lock-sync.timer
~/.local/bin/wallpaper-lock-sync status
~/.local/bin/wallpaper-lock-sync surfaces-mode
theme-toggle rollback --no-notify           # restore the newest backup
```

Common issues:

* **Settings apply does not trigger the full pipeline** — check that
  `theme-toggle-kcm-watch.path` is enabled and that `applied-lf` is readable.
  The watcher intentionally ignores unsupported LF IDs and changes made while
  `toggle.lock` is held.
* **Cursor reverts after login** — the cursor is pinned in `kcminputrc` and in
  the four patched LnF `defaults`; re-run `install.sh` if a theme was updated.
* **SDDM background did not change** — the helper needs `pkexec` authorization
  and `/usr/local/libexec/wallpaper-lock-sync-sddm` must be installed.
* **Splash shows the wrong wallpaper** — run `~/.local/bin/wallpaper-lock-sync splash`.
* **Wallpaper does not reload after a color-scheme change** — the QML patch in
  `patches/wallpaper-imagestackview-qml.patch` must be present in both
  `org.kde.image` and `a2n.blur`.

---
## 9. Security and provenance

No credentials, tokens or secrets are stored in this repository. The only
privileged component is `root-helper/wallpaper-lock-sync-sddm`, which validates
theme and cursor names, restricts image sources to the invoking user's home,
validates the SDDM theme read from configuration, and refuses cursor themes
containing symlinks before publishing them as root. No sudoers entry or custom
Polkit action is required; `pkexec` handles authorization.

Hardcoded `/home/karel` paths are preserved only in `legacy/` as historical
baselines; `legacy/` is not installed by `install.sh` and should not be run
as-is. Active scripts use `$HOME`/XDG variables. Editor history, Plasma notes,
logs, backups and machine-specific live configs are excluded.

---
## License

This repository is licensed under the [GPL-3.0-only](LICENSE) license.

Third-party visual themes, icons, cursors, wallpapers, and KDE packages are
not redistributed here; install them from their upstream sources and respect
their licenses. Patches target KDE/vinceliuice packages and retain upstream
licensing where applicable.

---
## Credits

- KDE Plasma/Breeze splash QML and loading spinners (GPL-2.0-or-later): basis
  for `splash/`.
- vinceliuice WhiteSur/Mac theme collections: upstream visual themes referenced
  in `assets/MANIFEST.md`.
- a2n.blur: wallpaper plugin referenced in `assets/MANIFEST.md`.
- Line Awesome: font referenced by the DIYS bar example.
