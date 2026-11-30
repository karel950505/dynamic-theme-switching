#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_BIN="${HOME}/.local/bin"
DATA_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}"
CONFIG_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}"
SYSTEMD_DIR="${CONFIG_DIR}/systemd/user"
SUDO="${SUDO:-sudo}"

log() { printf '\n==> %s\n' "$*"; }

apply_patch() {
    local patch="$1" rel="$2" source="$3" target="$4" tmp
    [[ -f "$source" ]] || { printf 'skip (not installed): %s\n' "$source"; return 0; }
    tmp="$(mktemp -d)"
    mkdir -p "$(dirname -- "${tmp}/${rel}")" "$(dirname -- "${target}")"
    cp -- "$source" "${tmp}/${rel}"
    patch -d "$tmp" -p1 --forward < "${REPO_DIR}/patches/${patch}"
    install -m 644 "${tmp}/${rel}" "${target}"
    rm -rf -- "$tmp"
}

log "This installs the dynamic theme switching scripts and patches."
log "User files go under ${HOME}; root files go to /usr/bin and /usr/local/libexec."
read -r -p "Continue? [y/N] " answer
[[ "$answer" =~ ^[Yy]$ ]] || { printf 'Aborted.\n'; exit 1; }

log "Installing user scripts"
mkdir -p "$LOCAL_BIN"
install -m 755 "$REPO_DIR"/bin/* "$LOCAL_BIN"/

log "Installing DIYS bar wrappers and privileged helper"
"$SUDO" install -D -m 755 "$REPO_DIR/diys/change_konsave_and_sddm_theme" /usr/bin/change_konsave_and_sddm_theme
"$SUDO" install -D -m 755 "$REPO_DIR/diys/interactive-theme_swithcher_to_use_with_diys_applet" /usr/bin/interactive-theme_swithcher_to_use_with_diys_applet
"$SUDO" install -D -m 755 "$REPO_DIR/root-helper/wallpaper-lock-sync-sddm" /usr/local/libexec/wallpaper-lock-sync-sddm

log "Applying System Settings (KCM) patches"
apply_patch kcm-colors-main-qml.patch contents/ui/main.qml \
    /usr/share/kpackage/kcms/kcm_colors/contents/ui/main.qml \
    "$DATA_DIR/kpackage/kcms/kcm_colors/contents/ui/main.qml"
apply_patch kcm-desktoptheme-main-qml.patch contents/ui/main.qml \
    /usr/share/kpackage/kcms/kcm_desktoptheme/contents/ui/main.qml \
    "$DATA_DIR/kpackage/kcms/kcm_desktoptheme/contents/ui/main.qml"
apply_patch kcm-kwindecoration-themes-qml.patch contents/ui/Themes.qml \
    /usr/share/kpackage/kcms/kcm_kwindecoration/contents/ui/Themes.qml \
    "$DATA_DIR/kpackage/kcms/kcm_kwindecoration/contents/ui/Themes.qml"
apply_patch kcm-lookandfeel-main-qml.patch contents/ui/main.qml \
    /usr/share/kpackage/kcms/kcm_lookandfeel/contents/ui/main.qml \
    "$DATA_DIR/kpackage/kcms/kcm_lookandfeel/contents/ui/main.qml"
apply_patch kcm-plymouth-main-qml.patch contents/ui/main.qml \
    /usr/share/kpackage/kcms/kcm_plymouth/contents/ui/main.qml \
    "$DATA_DIR/kpackage/kcms/kcm_plymouth/contents/ui/main.qml"
apply_patch kcm-splashscreen-main-qml.patch contents/ui/main.qml \
    /usr/share/kpackage/kcms/kcm_splashscreen/contents/ui/main.qml \
    "$DATA_DIR/kpackage/kcms/kcm_splashscreen/contents/ui/main.qml"

log "Patching wallpaper reload on color-scheme changes"
apply_patch wallpaper-imagestackview-qml.patch contents/ui/ImageStackView.qml \
    /usr/share/plasma/wallpapers/org.kde.image/contents/ui/ImageStackView.qml \
    "$DATA_DIR/plasma/wallpapers/org.kde.image/contents/ui/ImageStackView.qml"
if [[ -f "$DATA_DIR/plasma/wallpapers/org.kde.image/contents/ui/ImageStackView.qml" && \
      -d "$DATA_DIR/plasma/wallpapers/a2n.blur/contents/ui" ]]; then
    install -m 644 \
        "$DATA_DIR/plasma/wallpapers/org.kde.image/contents/ui/ImageStackView.qml" \
        "$DATA_DIR/plasma/wallpapers/a2n.blur/contents/ui/ImageStackView.qml"
fi

log "Pinning cursor theme in Global Theme defaults"
for name in MacGoldenGate-Dark MacGoldenGate-Light MacTahoe-Dark MacTahoe-Light; do
    target="$DATA_DIR/plasma/look-and-feel/com.github.vinceliuice.$name/contents/defaults"
    apply_patch "lookandfeel-$name-defaults.patch" contents/defaults "$target" "$target"
done

log "Installing systemd user units"
mkdir -p "$SYSTEMD_DIR"
install -m 644 "$REPO_DIR"/systemd-user/* "$SYSTEMD_DIR"/
systemctl --user daemon-reload
systemctl --user enable --now theme-toggle-kcm-watch.path
systemctl --user enable --now wallpaper-lock-sync.path wallpaper-lock-sync.service
systemctl --user enable wallpaper-lock-sync.timer

log "Installing autostart entry"
mkdir -p "$CONFIG_DIR/autostart"
install -m 644 "$REPO_DIR/autostart/theme-toggle-tray.desktop" "$CONFIG_DIR/autostart/"

log "Installing dynamic splash template"
mkdir -p "$DATA_DIR/plasma/look-and-feel/org.karel.wallpaperlocksync.splash"
cp -a "$REPO_DIR"/splash/. "$DATA_DIR/plasma/look-and-feel/org.karel.wallpaperlocksync.splash/"

log "Installing example configs (existing configs are left untouched)"
[[ -f "$CONFIG_DIR/konsave/conf.yaml" ]] || \
    install -D -m 644 "$REPO_DIR/configs/konsave/conf.yaml.example" "$CONFIG_DIR/konsave/conf.yaml"
[[ -f "$CONFIG_DIR/theme-toggle/schedule.conf" ]] || \
    install -D -m 644 "$REPO_DIR/configs/theme-toggle/schedule.conf.example" "$CONFIG_DIR/theme-toggle/schedule.conf"

log "Done"
printf 'Dependencies to verify: konsave, kreadconfig5/6, kwriteconfig5/6, qdbus,\n'
printf 'plasma-apply-lookandfeel, plasma-apply-desktoptheme, plasma-apply-cursortheme,\n'
printf 'PyYAML, PyQt5, pkexec, patch, systemctl --user.\n'
printf 'Schedule timer is installed but not enabled; enable it with:\n'
printf '  systemctl --user enable --now theme-toggle-schedule.timer\n'
printf 'Regenerate the splash from the current wallpaper with:\n'
printf '  ~/.local/bin/wallpaper-lock-sync splash\n'
