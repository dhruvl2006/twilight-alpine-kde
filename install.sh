#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.cache/twilight-alpine-backup-$(date +%Y%m%d-%H%M%S)"
USER_DISPLAY="${USER_DISPLAY:-$(getent passwd "$USER" | cut -d: -f5 | cut -d, -f1)}"
USER_DISPLAY="${USER_DISPLAY:-${USER^}}"

WITH_SPOTLIGHT=1
WITH_DYNAMIC_WP=1
WITH_CONFIGS=1
WITH_SDDM=0
ASSUME_YES=0

usage() {
    cat <<EOF
Usage: ./install.sh [options]

Options:
  --yes                    Skip confirmation prompt
  --no-spotlight           Skip custom Alt+Space Spotlight (keep stock KRunner)
  --no-dynamic-wallpaper   Skip morning/afternoon/night wallpaper timer
  --no-configs             Skip kitty, fastfetch, gtk-4.0, and dolphin tweaks
  --with-sddm              Copy SDDM theme to /usr/share/sddm/themes/ (uses sudo)
  -h, --help               Show this help
EOF
}

for arg in "$@"; do
    case "$arg" in
        --yes) ASSUME_YES=1 ;;
        --no-spotlight) WITH_SPOTLIGHT=0 ;;
        --no-dynamic-wallpaper) WITH_DYNAMIC_WP=0 ;;
        --no-configs) WITH_CONFIGS=0 ;;
        --with-sddm) WITH_SDDM=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg"; usage; exit 1 ;;
    esac
done

echo "Twilight Alpine KDE Installer"
echo "  Target user : $USER"
echo "  Backup dir  : $BACKUP_DIR"
echo "  Spotlight   : $([ "$WITH_SPOTLIGHT" -eq 1 ] && echo yes || echo no)"
echo "  Dynamic WP  : $([ "$WITH_DYNAMIC_WP" -eq 1 ] && echo yes || echo no)"
echo "  App configs : $([ "$WITH_CONFIGS" -eq 1 ] && echo yes || echo no)"
echo "  SDDM theme  : $([ "$WITH_SDDM" -eq 1 ] && echo yes || echo no)"
echo

if [ "$ASSUME_YES" -eq 0 ]; then
    read -r -p "Continue and back up existing configs? [y/N] " ans
    [[ "$ans" =~ ^[Yy]$ ]] || { echo "Cancelled."; exit 0; }
fi

# 1. Backup existing user configs
mkdir -p "$BACKUP_DIR"
for f in kdeglobals kwinrc plasmashellrc kscreenlockerrc plasmanotifyrc dolphinrc plasma-org.kde.plasma.desktop-appletsrc; do
    [ -f "$HOME/.config/$f" ] && cp -a "$HOME/.config/$f" "$BACKUP_DIR/"
done
[ -d "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop" ] && \
    cp -a "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop" "$BACKUP_DIR/shell-override"
echo "$BACKUP_DIR" > "$HOME/.cache/twilight-alpine-latest-backup"

# 2. Install themes, Aurorae decoration, Panel Colorizer preset, and wallpapers
mkdir -p "$HOME/.local/share/color-schemes" \
         "$HOME/.local/share/plasma/desktoptheme" \
         "$HOME/.local/share/aurorae/themes" \
         "$HOME/.local/share/plasma/plasmoids" \
         "$HOME/.config/panel-colorizer/presets" \
         "$HOME/Pictures/Wallpapers" \
         "$HOME/.local/bin" \
         "$HOME/.config/systemd/user" \
         "$HOME/.local/share/applications" \
         "$HOME/.local/share/dbus-1/services"

cp -f "$REPO_DIR/themes/color-schemes/ObsidianGlass.colors" "$HOME/.local/share/color-schemes/"
rm -rf "$HOME/.local/share/plasma/desktoptheme/ObsidianGlass"
cp -r "$REPO_DIR/themes/desktoptheme/ObsidianGlass" "$HOME/.local/share/plasma/desktoptheme/"
if [ -d "$REPO_DIR/themes/aurorae/NexusTwilight" ]; then
    rm -rf "$HOME/.local/share/aurorae/themes/NexusTwilight"
    cp -r "$REPO_DIR/themes/aurorae/NexusTwilight" "$HOME/.local/share/aurorae/themes/"
fi

rm -rf "$HOME/.config/panel-colorizer/presets/ObsidianGlassTopBar"
cp -r "$REPO_DIR/panel-colorizer/ObsidianGlassTopBar" "$HOME/.config/panel-colorizer/presets/"

cp -f "$REPO_DIR/wallpapers/twilight-alpine-wallpaper.png" "$HOME/Pictures/Wallpapers/"
mkdir -p "$HOME/Pictures/Wallpapers/dynamic"
cp -f "$REPO_DIR/wallpapers/dynamic/"*.png "$HOME/Pictures/Wallpapers/dynamic/"

# 3. Install custom plasmoids and substitute placeholders
for p in "$REPO_DIR/plasmoids/"*; do
    name="$(basename "$p")"
    rm -rf "$HOME/.local/share/plasma/plasmoids/$name"
    cp -r "$p" "$HOME/.local/share/plasma/plasmoids/$name"
done

find "$HOME/.local/share/plasma/plasmoids" -type f \( -name "*.qml" -o -name "*.py" -o -name "*.json" \) -print0 | \
    xargs -0 sed -i -e "s|__HOME__|$HOME|g" -e "s|__USER_DISPLAY__|$USER_DISPLAY|g"
chmod +x "$HOME/.local/share/plasma/plasmoids/org.twilight.alpine.mediamini/contents/scripts/"*.py 2>/dev/null || true

# 4. Install local Plasma 6 shell lockscreen override based on the host's installed Plasma version
if [ -d /usr/share/plasma/shells/org.kde.plasma.desktop ]; then
    SHELL_DST="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
    rm -rf "$SHELL_DST"
    mkdir -p "$SHELL_DST"
    cp -r /usr/share/plasma/shells/org.kde.plasma.desktop/. "$SHELL_DST/"
    cp -f "$REPO_DIR/lockscreen/"* "$SHELL_DST/contents/lockscreen/"
    sed -i -e "s|__HOME__|$HOME|g" -e "s|__USER_DISPLAY__|$USER_DISPLAY|g" "$SHELL_DST/contents/lockscreen/LockScreenUi.qml"
else
    echo "Warning: /usr/share/plasma/shells/org.kde.plasma.desktop not found; skipping lock screen override."
fi

# 5. Optional Alt+Space Spotlight (replaces KRunner desktop typing)
if [ "$WITH_SPOTLIGHT" -eq 1 ]; then
    rm -rf "$HOME/.local/share/nexus-spotlight"
    cp -r "$REPO_DIR/spotlight" "$HOME/.local/share/nexus-spotlight"
    rm -f "$HOME/.local/share/nexus-spotlight/"*.in
    sed -i -e "s|__HOME__|$HOME|g" "$HOME/.local/share/nexus-spotlight/spotlight.qml" "$HOME/.local/share/nexus-spotlight/spotlight.py"
    sed -e "s|__HOME__|$HOME|g" "$REPO_DIR/spotlight/nexus-spotlight.service.in" > "$HOME/.config/systemd/user/nexus-spotlight.service"
    sed -e "s|__HOME__|$HOME|g" "$REPO_DIR/spotlight/org.kde.krunner.service.in" > "$HOME/.local/share/dbus-1/services/org.kde.krunner.service"
    cp -f "$REPO_DIR/spotlight/nexus-spotlight.desktop.in" "$HOME/.local/share/applications/nexus-spotlight.desktop"
    systemctl --user mask plasma-krunner.service 2>/dev/null || true
    systemctl --user daemon-reload
    systemctl --user enable --now nexus-spotlight.service || true
fi

# 6. Optional dynamic wallpaper timer
if [ "$WITH_DYNAMIC_WP" -eq 1 ]; then
    cp -f "$REPO_DIR/scripts/twilight-wallpaper.sh" "$HOME/.local/bin/twilight-wallpaper.sh"
    chmod +x "$HOME/.local/bin/twilight-wallpaper.sh"
    sed -e "s|__HOME__|$HOME|g" "$REPO_DIR/scripts/twilight-wallpaper.service.in" > "$HOME/.config/systemd/user/twilight-wallpaper.service"
    cp -f "$REPO_DIR/scripts/twilight-wallpaper.timer" "$HOME/.config/systemd/user/twilight-wallpaper.timer"
    systemctl --user daemon-reload
    systemctl --user enable --now twilight-wallpaper.timer || true
fi

# 7. Optional app configs (kitty, fastfetch, gtk-4.0, dolphin)
if [ "$WITH_CONFIGS" -eq 1 ]; then
    mkdir -p "$HOME/.config/kitty" "$HOME/.config/fastfetch" "$HOME/.config/gtk-4.0"
    [ -f "$HOME/.config/kitty/kitty.conf" ] && cp -a "$HOME/.config/kitty/kitty.conf" "$BACKUP_DIR/kitty.conf"
    cp -f "$REPO_DIR/configs/kitty/kitty.conf" "$HOME/.config/kitty/kitty.conf"
    cp -f "$REPO_DIR/configs/fastfetch/config.jsonc" "$HOME/.config/fastfetch/config.jsonc"
    cp -f "$REPO_DIR/configs/fastfetch/arch.txt" "$HOME/.config/fastfetch/arch.txt"
    cp -f "$REPO_DIR/configs/gtk-4.0/colors.css" "$HOME/.config/gtk-4.0/colors.css"
    kwriteconfig6 --file dolphinrc --group General --key RememberOpenedTabs true
    kwriteconfig6 --file dolphinrc --group General --key ShowFullPath false
fi

# 8. Apply Plasma theme, notifications, KWin, and lock screen config
kwriteconfig6 --file kdeglobals --group General --key ColorScheme ObsidianGlass
kwriteconfig6 --file plasmarc --group Theme --key name ObsidianGlass
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae.v2
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme __aurorae__svg__NexusTwilight
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName thumbnail_grid
kwriteconfig6 --file kwinrc --group Round-Corners --key Size 14
kwriteconfig6 --file kwinrc --group Round-Corners --key ActiveOutlineAlpha 90
kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineAlpha 18
kwriteconfig6 --file plasmanotifyrc --group Notifications --key PopupPosition TopRight
kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key alwaysShowClock true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key hideClockWhenIdle false
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "$HOME/Pictures/Wallpapers/twilight-alpine-wallpaper.png"
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key PreviewImage "$HOME/Pictures/Wallpapers/twilight-alpine-wallpaper.png"

if [ -d "$HOME/.local/share/icons/Papirus-Dark" ] || [ -d /usr/share/icons/Papirus-Dark ]; then
    kwriteconfig6 --file kdeglobals --group Icons --key Theme Papirus-Dark
fi

# 9. Optional SDDM theme installation
if [ "$WITH_SDDM" -eq 1 ]; then
    sudo cp -r "$REPO_DIR/sddm/twilight-alpine" /usr/share/sddm/themes/
    printf "[Theme]\nCurrent=twilight-alpine\n" | sudo tee /etc/sddm.conf.d/kde_settings.conf >/dev/null
    echo "SDDM theme installed: twilight-alpine"
fi

# 10. Rebuild caches and reload Plasma / KWin
rm -f "$HOME/.cache/icon-cache.kcache"
kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
systemctl --user restart plasma-plasmashell.service 2>/dev/null || true

echo
echo "Done! Add the Twilight widgets to your top panel, bottom dock, and desktop in Edit Mode."
echo "Optional: set weather coordinates in ~/.local/share/plasma/plasmoids/org.twilight.alpine.mediamini/contents/scripts/{status,light_status}.py"
echo "To revert, run ./uninstall.sh"
