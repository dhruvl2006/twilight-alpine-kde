#!/usr/bin/env bash
set -euo pipefail

BACKUP_PTR="$HOME/.cache/twilight-alpine-latest-backup"
BACKUP_DIR=""
if [ -f "$BACKUP_PTR" ]; then
    BACKUP_DIR="$(cat "$BACKUP_PTR")"
fi

echo "Uninstalling Twilight Alpine KDE..."

# Disable optional services
systemctl --user disable --now twilight-wallpaper.timer 2>/dev/null || true
systemctl --user disable --now nexus-spotlight.service 2>/dev/null || true
rm -f "$HOME/.config/systemd/user/twilight-wallpaper.service" \
      "$HOME/.config/systemd/user/twilight-wallpaper.timer" \
      "$HOME/.config/systemd/user/nexus-spotlight.service" \
      "$HOME/.local/share/dbus-1/services/org.kde.krunner.service" \
      "$HOME/.local/share/applications/nexus-spotlight.desktop" \
      "$HOME/.local/bin/twilight-wallpaper.sh"
systemctl --user unmask plasma-krunner.service 2>/dev/null || true
systemctl --user daemon-reload || true

# Remove local plasmoids and lock screen shell override
for p in brand workspace mediamini dock hero clock system focus media; do
    rm -rf "$HOME/.local/share/plasma/plasmoids/org.twilight.alpine.$p"
done
rm -rf "$HOME/.local/share/nexus-spotlight" \
       "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop" \
       "$HOME/.local/share/plasma/desktoptheme/ObsidianGlass" \
       "$HOME/.local/share/color-schemes/ObsidianGlass.colors" \
       "$HOME/.local/share/aurorae/themes/NexusTwilight" \
       "$HOME/.config/panel-colorizer/presets/ObsidianGlassTopBar"

# Restore latest backup if available
if [ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ]; then
    echo "Restoring backup from $BACKUP_DIR..."
    for f in kdeglobals kwinrc plasmashellrc kscreenlockerrc plasmanotifyrc dolphinrc plasma-org.kde.plasma.desktop-appletsrc; do
        [ -f "$BACKUP_DIR/$f" ] && cp -a "$BACKUP_DIR/$f" "$HOME/.config/$f"
    done
    [ -f "$BACKUP_DIR/kitty.conf" ] && cp -a "$BACKUP_DIR/kitty.conf" "$HOME/.config/kitty/kitty.conf"
    [ -d "$BACKUP_DIR/shell-override" ] && cp -a "$BACKUP_DIR/shell-override" "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
fi

rm -f "$HOME/.cache/icon-cache.kcache"
kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
systemctl --user restart plasma-plasmashell.service 2>/dev/null || true

echo "Uninstall complete. If you installed the SDDM theme, reset /etc/sddm.conf.d/kde_settings.conf manually."
