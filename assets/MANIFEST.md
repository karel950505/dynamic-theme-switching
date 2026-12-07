# Asset manifest

The scripts and patches in this repository are the complete source of truth for
the switching logic. The visual assets they consume are large, mostly upstream
theme packages, and are intentionally **not committed**, except for the neutral
`splash/` sample images. This file records where
each one lives on the configured machine and where to obtain it.

## Installed theme packages (external, upstream)

All are under `~/.local/share/plasma/look-and-feel/`:

| Package | Notes |
| --- | --- |
| `com.github.vinceliuice.MacVentura-Dark` / `-Light` | Active family; used by system settings landing tiles. |
| `com.github.vinceliuice.MacSonoma-Dark` / `-Light` | |
| `com.github.vinceliuice.MacTahoe-Dark` / `-Light` | `contents/defaults` patched by `patches/lookandfeel-MacTahoe-*-defaults.patch`. |
| `com.github.vinceliuice.MacGoldenGate-Dark` / `-Light` | `contents/defaults` patched by `patches/lookandfeel-MacGoldenGate-*-defaults.patch`. |
| `com.github.vinceliuice.Monterey-dark` / `com.github.vinceliuice.Monterey` | |
| `com.github.vinceliuice.WhiteSur-dark` / `com.github.vinceliuice.WhiteSur` / `com.github.vinceliuice.WhiteSur-alt` | `WhiteSur-alt` has no light/dark pair and is skipped by the watcher. |
| `org.karel.wallpaperlocksync.splash` | Generated locally; source template is committed in `splash/`. |

Upstream source: the WhiteSur / Mac theme collections by vinceliuice on KDE
Store / GitHub. Install them with Discover, `plasma-apply-lookandfeel`, or by
copying the package directory into `~/.local/share/plasma/look-and-feel/`.

## Wallpapers (external)

Under `~/.local/share/wallpapers/`: `MacVentura`, `MacSonoma`, `MacTahoe`,
`MacGoldenGate`, `MacMonterey`, `MacWhiteSur`, `MacBigSur-Sedimentary-Rock`,
`MacBigSur-Sedimentary-Rock-II/-III`, `MacBigSur-Lone-Tree`, `MacTahoe-Beach`,
`Palettes-Black/-Blue/-Green/-Purple/-Orange`.

The wallpaper plugin used for the active desktop is `a2n.blur` (user plugin);
its QML patch is in `patches/wallpaper-imagestackview-qml.patch`. The same patch
is applied to `org.kde.image` in the user tree.

## Icon, cursor, decoration and Qt/Kvantum themes (external)

- Icon themes: `~/.local/share/icons/` (`MacTahoe*`, `WhiteSur*`, `hicolor`, small
  overrides).
- Cursor theme: `/usr/share/icons/WhiteSur-cursors` (root-owned); all switching
  paths pin this cursor and the patched LnF defaults agree with it.
- Aurorae: `~/.local/share/aurorae/themes/` (`Mkos-BigSur*`, `Monterey*`,
  `WhiteSur*`).
- Kvantum: `~/.config/Kvantum/` (`MacSonoma`, `MacTahoe`, `MacVentura`, `McSur-*`,
  `Mkos-BigSur*`, `Monterey*`, `WhiteSur`, `ArcDusk-dark`).
- Color schemes: the `.colors` files shipped with the LnF packages.

## Konsave profiles (external data)

`~/.config/konsave/profiles/` holds 13 profiles:
`MacVentura-{Dark,Light}`, `MacSonoma-{Dark,Light}`,
`MacTahoe-{Dark,Light}`, `MacGoldenGate-{Dark,Light}`,
`MacMonterey-{Dark,Light}`, `MacWhiteSur-{Dark,Light,Alt}`.

Only visual entries are applied from a profile (`gtk-2.0`, `gtk-3.0`, `gtk-4.0`,
`gtkrc`, `gtkrc-2.0`, `Kvantum`, `breezerc`, `oxygenrc`, `lightlyrc`); shortcuts,
session, applications and panel/wallpaper state are never copied. Rebuild the
profiles with Konsave on the target machine; `configs/konsave/conf.yaml.example`
is the configuration snapshot.

## SDDM

Themes are upstream under `/usr/share/sddm/themes/`. The root helper writes
`theme.conf.user` and `/etc/sddm.conf.d/kde_settings.conf`; originals are
snapshotted under `/var/cache/wallpaper-lock-sync/theme-originals/`. These are
runtime state, not repository content.

## Regenerating the splash package

`splash/` in this repository is the committed template. On the live system the
package at `~/.local/share/plasma/look-and-feel/org.karel.wallpaperlocksync.splash/`
is regenerated from the current wallpaper by:

```
~/.local/bin/wallpaper-lock-sync splash
```

That command regenerates `contents/splash/images/background.jpg`, the previews,
`metadata.desktop`, `metadata.json` and `Splash.qml`, then selects the splash in
`~/.config/ksplashrc`.

## Committed splash samples

The `splash/` template contains neutral placeholder images only. Runtime
`wallpaper-lock-sync splash` regenerates `background.jpg`, previews, metadata
and `Splash.qml` from the current wallpaper. Do not commit Apple-branded or
other third-party visual assets here.
