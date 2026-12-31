#!/usr/bin/env bash
set -euo pipefail

BACKUP_PTR="$HOME/.cache/twilight-alpine-latest-backup"
SDDM_THEME_DST="/usr/share/sddm/themes/twilight-alpine"
SDDM_DROPIN="/etc/sddm.conf.d/99-twilight-alpine.conf"

BACKUP_DIR=""
if [ -f "$BACKUP_PTR" ]; then
    candidate="$(cat "$BACKUP_PTR")"
    if [ -n "$candidate" ] && [ -d "$candidate" ]; then
        BACKUP_DIR="$candidate"
    fi
fi

is_safe_rel() {
    local rel="$1"
    [ -n "$rel" ] || return 1
    case "$rel" in
        /*|..|../*|*/..|*/../*) return 1 ;;
    esac
    return 0
}

printf 'Uninstalling Twilight Alpine KDE...\n'

# Disable optional services
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user disable --now twilight-wallpaper.timer 2>/dev/null || true
    systemctl --user disable --now nexus-spotlight.service 2>/dev/null || true
    systemctl --user unmask plasma-krunner.service 2>/dev/null || true
    systemctl --user daemon-reload 2>/dev/null || true
fi

# Remove SDDM drop-in and theme if recorded by install.sh
if [ -n "$BACKUP_DIR" ] && [ -f "$BACKUP_DIR/sddm-installed" ]; then
    if command -v sudo >/dev/null 2>&1; then
        printf 'Removing SDDM drop-in %s and theme %s...\n' "$SDDM_DROPIN" "$SDDM_THEME_DST"
        sudo rm -f "$SDDM_DROPIN"
        sudo rm -rf "$SDDM_THEME_DST"
    else
        printf 'Warning: sudo not found; remove %s and %s manually.\n' "$SDDM_DROPIN" "$SDDM_THEME_DST" >&2
    fi
fi

if [ -n "$BACKUP_DIR" ] && [ -f "$BACKUP_DIR/manifest.version" ]; then
    # Remove files/dirs that did not exist before install
    if [ -f "$BACKUP_DIR/created.list" ]; then
        while IFS= read -r rel; do
            if ! is_safe_rel "$rel"; then
                continue
            fi
            rm -rf "${HOME:?}/$rel"
        done < "$BACKUP_DIR/created.list"
    fi

    # Restore original pre-theme files/dirs
    if [ -f "$BACKUP_DIR/backed-up.list" ]; then
        printf 'Restoring pre-theme backup from %s...\n' "$BACKUP_DIR"
        while IFS= read -r rel; do
            if ! is_safe_rel "$rel"; then
                continue
            fi
            if [ -e "$BACKUP_DIR/files/$rel" ] || [ -L "$BACKUP_DIR/files/$rel" ]; then
                rm -rf "${HOME:?}/$rel"
                mkdir -p "$HOME/$(dirname "$rel")"
                cp -a "$BACKUP_DIR/files/$rel" "$HOME/$rel"
            fi
        done < "$BACKUP_DIR/backed-up.list"
    fi

    rm -f "$BACKUP_PTR"
else
    # Fallback for older installs without a v2 manifest
    rm -f "$HOME/.config/systemd/user/twilight-wallpaper.service" \
          "$HOME/.config/systemd/user/twilight-wallpaper.timer" \
          "$HOME/.config/systemd/user/nexus-spotlight.service" \
          "$HOME/.local/share/dbus-1/services/org.kde.krunner.service" \
          "$HOME/.local/share/applications/nexus-spotlight.desktop" \
          "$HOME/.local/bin/twilight-wallpaper.sh"
    for p in brand workspace mediamini dock hero clock system focus media; do
        rm -rf "$HOME/.local/share/plasma/plasmoids/org.twilight.alpine.$p"
    done
    rm -rf "$HOME/.local/share/nexus-spotlight" \
           "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop" \
           "$HOME/.local/share/plasma/desktoptheme/ObsidianGlass" \
           "$HOME/.local/share/color-schemes/ObsidianGlass.colors" \
           "$HOME/.local/share/aurorae/themes/NexusTwilight" \
           "$HOME/.config/panel-colorizer/presets/ObsidianGlassTopBar"
    if [ -n "$BACKUP_DIR" ]; then
        printf 'Restoring legacy backup from %s...\n' "$BACKUP_DIR"
        for f in kdeglobals plasmarc kwinrc plasmashellrc kscreenlockerrc plasmanotifyrc dolphinrc plasma-org.kde.plasma.desktop-appletsrc; do
            [ -f "$BACKUP_DIR/$f" ] && cp -a "$BACKUP_DIR/$f" "$HOME/.config/$f"
        done
        [ -f "$BACKUP_DIR/kitty.conf" ] && cp -a "$BACKUP_DIR/kitty.conf" "$HOME/.config/kitty/kitty.conf"
        [ -f "$BACKUP_DIR/config.jsonc" ] && cp -a "$BACKUP_DIR/config.jsonc" "$HOME/.config/fastfetch/config.jsonc"
        [ -f "$BACKUP_DIR/arch.txt" ] && cp -a "$BACKUP_DIR/arch.txt" "$HOME/.config/fastfetch/arch.txt"
        [ -f "$BACKUP_DIR/colors.css" ] && cp -a "$BACKUP_DIR/colors.css" "$HOME/.config/gtk-4.0/colors.css"
        [ -d "$BACKUP_DIR/shell-override" ] && cp -a "$BACKUP_DIR/shell-override" "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
        rm -f "$BACKUP_PTR"
    fi
fi

rm -f "$HOME/.cache/icon-cache.kcache"
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
fi
if command -v qdbus6 >/dev/null 2>&1; then
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
fi
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user restart plasma-plasmashell.service 2>/dev/null || true
fi

printf 'Uninstall complete.\n'
