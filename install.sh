#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_PTR="$HOME/.cache/twilight-alpine-latest-backup"
USER_DISPLAY="${USER_DISPLAY:-$(getent passwd "$USER" 2>/dev/null | cut -d: -f5 | cut -d, -f1 || true)}"
USER_DISPLAY="${USER_DISPLAY:-${USER^}}"

CONFIG_BASE="${XDG_CONFIG_HOME:-$HOME/.config}"
WEATHER_CFG_DIR="$CONFIG_BASE/twilight-alpine"
WEATHER_CFG="$WEATHER_CFG_DIR/weather.json"
SDDM_THEME_DST="/usr/share/sddm/themes/twilight-alpine"
SDDM_DROPIN="/etc/sddm.conf.d/99-twilight-alpine.conf"

WITH_SPOTLIGHT=1
WITH_DYNAMIC_WP=1
WITH_CONFIGS=1
WITH_LOCKSCREEN=0
WITH_SDDM=0
ASSUME_YES=0
DRY_RUN=0

usage() {
    cat <<EOF
Usage: ./install.sh [options]

Options:
  --yes                    Skip confirmation prompt
  --dry-run                Print planned changes without modifying anything
  --with-lockscreen        Install custom Plasma lock screen override (copies
                           /usr/share/plasma/shells/org.kde.plasma.desktop locally)
  --with-sddm              Install SDDM theme and drop-in $SDDM_DROPIN
                           (uses sudo; leaves kde_settings.conf untouched)
  --no-spotlight           Skip custom Alt+Space Spotlight (keep stock KRunner)
  --no-dynamic-wallpaper   Skip morning/afternoon/night wallpaper timer
  --no-configs             Skip kitty, fastfetch, gtk-4.0, and dolphin tweaks
  -h, --help               Show this help
EOF
}

for arg in "$@"; do
    case "$arg" in
        --yes) ASSUME_YES=1 ;;
        --dry-run) DRY_RUN=1 ;;
        --with-lockscreen) WITH_LOCKSCREEN=1 ;;
        --with-sddm) WITH_SDDM=1 ;;
        --no-spotlight) WITH_SPOTLIGHT=0 ;;
        --no-dynamic-wallpaper) WITH_DYNAMIC_WP=0 ;;
        --no-configs) WITH_CONFIGS=0 ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n' "$arg" >&2; usage; exit 1 ;;
    esac
done

run_cmd() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

check_dependencies() {
    local -a missing=()
    local -a warnings=()

    local -a req_cmds=(
        "python3:python"
        "kwriteconfig6:kconfig"
        "qdbus6:qt6-tools"
        "playerctl:playerctl"
    )
    if [ "$WITH_SPOTLIGHT" -eq 1 ]; then
        req_cmds+=("gdbus:glib2")
    fi
    if [ "$WITH_SDDM" -eq 1 ]; then
        req_cmds+=("sudo:sudo")
    fi

    local entry cmd pkg
    for entry in "${req_cmds[@]}"; do
        cmd="${entry%%:*}"
        pkg="${entry##*:}"
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("command '$cmd' (package: $pkg)")
        fi
    done

    if [ "$WITH_SPOTLIGHT" -eq 1 ] && command -v python3 >/dev/null 2>&1; then
        if ! python3 -c "import PyQt6.QtWidgets, PyQt6.QtQml, PyQt6.QtDBus" >/dev/null 2>&1; then
            missing+=("Python module 'PyQt6' with QtWidgets/QtQml/QtDBus (package: python-pyqt6)")
        fi
    fi

    if [ "$WITH_LOCKSCREEN" -eq 1 ] && [ ! -d /usr/share/plasma/shells/org.kde.plasma.desktop ]; then
        missing+=("directory '/usr/share/plasma/shells/org.kde.plasma.desktop' (package: plasma-desktop)")
    fi

    local -a opt_cmds=(
        "systemctl:systemd (needed for timers and Spotlight service)"
        "kbuildsycoca6:kservice (rebuilds desktop cache)"
        "wl-copy:wl-clipboard (launcher Copy Command action)"
        "ktrash6:kio (dock Empty Trash action)"
    )
    if [ "$WITH_LOCKSCREEN" -eq 1 ]; then
        opt_cmds+=("plasmashell:plasma-workspace (records installed Plasma version)")
    fi
    for entry in "${opt_cmds[@]}"; do
        cmd="${entry%%:*}"
        pkg="${entry##*:}"
        if ! command -v "$cmd" >/dev/null 2>&1; then
            warnings+=("optional '$cmd' not found ($pkg)")
        fi
    done

    if [ "${#missing[@]}" -gt 0 ]; then
        printf 'Missing required dependencies:\n' >&2
        local m
        for m in "${missing[@]}"; do
            printf '  - %s\n' "$m" >&2
        done
        printf '\nInstall the missing dependencies and re-run ./install.sh.\n' >&2
        exit 1
    fi

    if [ "${#warnings[@]}" -gt 0 ]; then
        printf 'Optional tools missing (non-fatal):\n'
        local w
        for w in "${warnings[@]}"; do
            printf '  - %s\n' "$w"
        done
        printf '\n'
    fi
}

check_dependencies

# Determine backup directory (reuse existing v2 backup or convert legacy v1 backup)
REUSING_BACKUP=0
CONVERTING_LEGACY=0
BACKUP_DIR=""
if [ -f "$BACKUP_PTR" ]; then
    existing_dir="$(cat "$BACKUP_PTR")"
    if [ -n "$existing_dir" ] && [ -d "$existing_dir" ]; then
        BACKUP_DIR="$existing_dir"
        if [ -f "$existing_dir/manifest.version" ]; then
            REUSING_BACKUP=1
        else
            CONVERTING_LEGACY=1
        fi
    fi
fi
if [ "$REUSING_BACKUP" -eq 0 ] && [ "$CONVERTING_LEGACY" -eq 0 ]; then
    BACKUP_DIR="$HOME/.cache/twilight-alpine-backup-$(date +%Y%m%d-%H%M%S)"
fi

backup_note=""
if [ "$REUSING_BACKUP" -eq 1 ]; then
    backup_note=" (reusing original)"
elif [ "$CONVERTING_LEGACY" -eq 1 ]; then
    backup_note=" (converting legacy backup)"
fi

printf 'Twilight Alpine KDE Installer\n'
printf '  Target user : %s\n' "$USER"
printf '  Backup dir  : %s%s\n' "$BACKUP_DIR" "$backup_note"
printf '  Dry run     : %s\n' "$([ "$DRY_RUN" -eq 1 ] && printf 'yes' || printf 'no')"
printf '  Spotlight   : %s\n' "$([ "$WITH_SPOTLIGHT" -eq 1 ] && printf 'yes' || printf 'no')"
printf '  Dynamic WP  : %s\n' "$([ "$WITH_DYNAMIC_WP" -eq 1 ] && printf 'yes' || printf 'no')"
printf '  App configs : %s\n' "$([ "$WITH_CONFIGS" -eq 1 ] && printf 'yes' || printf 'no')"
printf '  Lock screen : %s\n' "$([ "$WITH_LOCKSCREEN" -eq 1 ] && printf 'yes' || printf 'no')"
printf '  SDDM theme  : %s\n' "$([ "$WITH_SDDM" -eq 1 ] && printf 'yes' || printf 'no')"
printf '\n'

if [ "$DRY_RUN" -eq 0 ] && [ "$ASSUME_YES" -eq 0 ]; then
    read -r -p "Continue and install Twilight Alpine KDE? [y/N] " ans
    [[ "$ans" =~ ^[Yy]$ ]] || { printf 'Cancelled.\n'; exit 0; }
fi

BACKED_UP_LIST="$BACKUP_DIR/backed-up.list"
CREATED_LIST="$BACKUP_DIR/created.list"
declare -A DRY_LEGACY_RECORDED=()

is_recorded() {
    local rel="$1"
    if [ "$DRY_RUN" -eq 1 ] && [ -n "${DRY_LEGACY_RECORDED[$rel]+x}" ]; then
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ] && [ "$CONVERTING_LEGACY" -eq 1 ]; then
        return 1
    fi
    if [ -f "$BACKED_UP_LIST" ] && grep -Fxq "$rel" "$BACKED_UP_LIST"; then
        return 0
    fi
    if [ -f "$CREATED_LIST" ] && grep -Fxq "$rel" "$CREATED_LIST"; then
        return 0
    fi
    return 1
}

record_legacy_created() {
    local rel="$1"
    [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ] || return 0
    if is_recorded "$rel"; then
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        DRY_LEGACY_RECORDED["$rel"]=1
        printf '[dry-run] mark legacy-installed %s as created\n' "$HOME/$rel"
    else
        printf '%s\n' "$rel" >> "$CREATED_LIST"
    fi
}

convert_legacy_backup() {
    local -a legacy_map=(
        "kdeglobals:.config/kdeglobals"
        "plasmarc:.config/plasmarc"
        "kwinrc:.config/kwinrc"
        "plasmashellrc:.config/plasmashellrc"
        "kscreenlockerrc:.config/kscreenlockerrc"
        "plasmanotifyrc:.config/plasmanotifyrc"
        "dolphinrc:.config/dolphinrc"
        "plasma-org.kde.plasma.desktop-appletsrc:.config/plasma-org.kde.plasma.desktop-appletsrc"
        "kitty.conf:.config/kitty/kitty.conf"
        "config.jsonc:.config/fastfetch/config.jsonc"
        "arch.txt:.config/fastfetch/arch.txt"
        "colors.css:.config/gtk-4.0/colors.css"
        "shell-override:.local/share/plasma/shells/org.kde.plasma.desktop"
    )
    # Paths the first release unconditionally backed up before overwriting.
    # If absent from the legacy backup but present now, v1 created them.
    local -a legacy_uncond_backed_up=(
        "kdeglobals:.config/kdeglobals"
        "kwinrc:.config/kwinrc"
        "plasmashellrc:.config/plasmashellrc"
        "kscreenlockerrc:.config/kscreenlockerrc"
        "plasmanotifyrc:.config/plasmanotifyrc"
        "dolphinrc:.config/dolphinrc"
        "plasma-org.kde.plasma.desktop-appletsrc:.config/plasma-org.kde.plasma.desktop-appletsrc"
        "shell-override:.local/share/plasma/shells/org.kde.plasma.desktop"
    )
    local -a legacy_twilight_paths=(
        ".local/share/color-schemes/ObsidianGlass.colors"
        ".local/share/plasma/desktoptheme/ObsidianGlass"
        ".local/share/aurorae/themes/NexusTwilight"
        ".config/panel-colorizer/presets/ObsidianGlassTopBar"
        "Pictures/Wallpapers/twilight-alpine-wallpaper.png"
        ".local/share/nexus-spotlight"
        ".config/systemd/user/nexus-spotlight.service"
        ".local/share/dbus-1/services/org.kde.krunner.service"
        ".local/share/applications/nexus-spotlight.desktop"
        ".local/bin/twilight-wallpaper.sh"
        ".config/systemd/user/twilight-wallpaper.service"
        ".config/systemd/user/twilight-wallpaper.timer"
    )
    local wp wp_name p name
    for wp in "$REPO_DIR/wallpapers/dynamic/"*.png; do
        [ -e "$wp" ] || continue
        wp_name="$(basename "$wp")"
        legacy_twilight_paths+=("Pictures/Wallpapers/dynamic/$wp_name")
    done
    for p in "$REPO_DIR/plasmoids/"*; do
        [ -d "$p" ] || continue
        name="$(basename "$p")"
        legacy_twilight_paths+=(".local/share/plasma/plasmoids/$name")
    done

    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] convert legacy backup %s to manifest v2\n' "$BACKUP_DIR"
    else
        printf 'Converting legacy backup to manifest v2: %s\n' "$BACKUP_DIR"
        mkdir -p "$BACKUP_DIR/files"
        : > "$BACKED_UP_LIST"
        : > "$CREATED_LIST"
    fi

    local entry legacy_name rel src
    for entry in "${legacy_map[@]}"; do
        legacy_name="${entry%%:*}"
        rel="${entry#*:}"
        src="$BACKUP_DIR/$legacy_name"
        if [ -e "$src" ] || [ -L "$src" ]; then
            if [ "$DRY_RUN" -eq 1 ]; then
                DRY_LEGACY_RECORDED["$rel"]=1
                printf '[dry-run] migrate legacy backup %s -> %s/files/%s\n' "$src" "$BACKUP_DIR" "$rel"
            else
                rm -rf "${BACKUP_DIR:?}/files/$rel"
                mkdir -p "$BACKUP_DIR/files/$(dirname "$rel")"
                cp -a "$src" "$BACKUP_DIR/files/$rel"
                printf '%s\n' "$rel" >> "$BACKED_UP_LIST"
            fi
        fi
    done

    for entry in "${legacy_uncond_backed_up[@]}"; do
        legacy_name="${entry%%:*}"
        rel="${entry#*:}"
        if [ ! -e "$BACKUP_DIR/$legacy_name" ] && [ ! -L "$BACKUP_DIR/$legacy_name" ]; then
            record_legacy_created "$rel"
        fi
    done

    for rel in "${legacy_twilight_paths[@]}"; do
        record_legacy_created "$rel"
    done

    local -a check_unbacked=("plasmarc:.config/plasmarc")
    if [ "$WITH_CONFIGS" -eq 1 ]; then
        check_unbacked+=(
            "kitty.conf:.config/kitty/kitty.conf"
            "config.jsonc:.config/fastfetch/config.jsonc"
            "arch.txt:.config/fastfetch/arch.txt"
            "colors.css:.config/gtk-4.0/colors.css"
        )
    fi
    local -a unbacked_notes=()
    for entry in "${check_unbacked[@]}"; do
        legacy_name="${entry%%:*}"
        rel="${entry#*:}"
        if [ ! -e "$BACKUP_DIR/$legacy_name" ] && [ ! -L "$BACKUP_DIR/$legacy_name" ] && { [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ]; }; then
            unbacked_notes+=("$rel")
        fi
    done
    if [ "${#unbacked_notes[@]}" -gt 0 ]; then
        printf 'Note: legacy backup had no original copy of: %s\n' "${unbacked_notes[*]}"
        printf '      Current files will be kept as the backup baseline rather than deleted on uninstall.\n'
    fi

    if [ "$DRY_RUN" -eq 0 ]; then
        # Write manifest.version last so an interrupted conversion can be retried cleanly
        printf '2\n' > "$BACKUP_DIR/manifest.version"
    fi
}

init_backup() {
    if [ "$REUSING_BACKUP" -eq 1 ]; then
        printf 'Keeping existing pre-theme backup: %s\n' "$BACKUP_DIR"
        if [ "$DRY_RUN" -eq 0 ]; then
            mkdir -p "$BACKUP_DIR/files"
            touch "$BACKED_UP_LIST" "$CREATED_LIST"
        fi
        return
    fi
    if [ "$CONVERTING_LEGACY" -eq 1 ]; then
        convert_legacy_backup
        return
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] create backup dir %s and pointer %s\n' "$BACKUP_DIR" "$BACKUP_PTR"
        return
    fi
    mkdir -p "$HOME/.cache" "$BACKUP_DIR/files"
    touch "$BACKED_UP_LIST" "$CREATED_LIST"
    printf '2\n' > "$BACKUP_DIR/manifest.version"
    printf '%s\n' "$BACKUP_DIR" > "$BACKUP_PTR"
}

record_path() {
    local rel="$1"
    local src="$HOME/$rel"
    if is_recorded "$rel"; then
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        if [ -e "$src" ] || [ -L "$src" ]; then
            printf '[dry-run] backup %s -> %s/files/%s\n' "$src" "$BACKUP_DIR" "$rel"
        else
            printf '[dry-run] mark created %s\n' "$src"
        fi
        return 0
    fi
    if [ -e "$src" ] || [ -L "$src" ]; then
        mkdir -p "$BACKUP_DIR/files/$(dirname "$rel")"
        cp -a "$src" "$BACKUP_DIR/files/$rel"
        printf '%s\n' "$rel" >> "$BACKED_UP_LIST"
    else
        printf '%s\n' "$rel" >> "$CREATED_LIST"
    fi
}

substitute_placeholders() {
    local dst="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] substitute placeholders in %s (__HOME__, __USER_DISPLAY__)\n' "$dst"
        return 0
    fi
    python3 - "$dst" "$HOME" "$USER_DISPLAY" <<'PY'
import pathlib, sys
dst = pathlib.Path(sys.argv[1])
home, user_display = sys.argv[2], sys.argv[3]
targets = [dst] if dst.is_file() else [p for p in dst.rglob("*") if p.is_file()]
for f in targets:
    if f.suffix in {".qml", ".py", ".json"}:
        txt = f.read_text(encoding="utf-8")
        new = txt.replace("__HOME__", home).replace("__USER_DISPLAY__", user_display)
        if new != txt:
            f.write_text(new, encoding="utf-8")
PY
}

render_template() {
    local src="$1"
    local dst="$2"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] render %s -> %s\n' "$src" "$dst"
        return 0
    fi
    python3 - "$src" "$dst" "$HOME" "$USER_DISPLAY" <<'PY'
import pathlib, sys
src, dst = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
home, user_display = sys.argv[3], sys.argv[4]
dst.parent.mkdir(parents=True, exist_ok=True)
txt = src.read_text(encoding="utf-8")
dst.write_text(txt.replace("__HOME__", home).replace("__USER_DISPLAY__", user_display), encoding="utf-8")
PY
}

write_default_weather_config() {
    if [ -f "$WEATHER_CFG" ]; then
        printf 'Keeping existing weather config: %s\n' "$WEATHER_CFG"
        return 0
    fi
    case "$WEATHER_CFG" in
        "$HOME/"*) record_path "${WEATHER_CFG#"$HOME"/}" ;;
    esac
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] write default weather config %s\n' "$WEATHER_CFG"
        return 0
    fi
    mkdir -p "$WEATHER_CFG_DIR"
    printf '{\n  "latitude": 0.0,\n  "longitude": 0.0\n}\n' > "$WEATHER_CFG"
}

write_sddm_dropin() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] sudo tee %s ([Theme] Current=twilight-alpine)\n' "$SDDM_DROPIN"
        return 0
    fi
    printf '[Theme]\nCurrent=twilight-alpine\n' | sudo tee "$SDDM_DROPIN" >/dev/null
}

init_backup

# 1. Record backups / newly created paths for themes, preset, wallpapers
run_cmd mkdir -p "$HOME/.local/share/color-schemes" \
                 "$HOME/.local/share/plasma/desktoptheme" \
                 "$HOME/.local/share/aurorae/themes" \
                 "$HOME/.local/share/plasma/plasmoids" \
                 "$HOME/.config/panel-colorizer/presets" \
                 "$HOME/Pictures/Wallpapers/dynamic"

record_path ".local/share/color-schemes/ObsidianGlass.colors"
run_cmd cp -f "$REPO_DIR/themes/color-schemes/ObsidianGlass.colors" "$HOME/.local/share/color-schemes/"

record_path ".local/share/plasma/desktoptheme/ObsidianGlass"
run_cmd rm -rf "$HOME/.local/share/plasma/desktoptheme/ObsidianGlass"
run_cmd cp -r "$REPO_DIR/themes/desktoptheme/ObsidianGlass" "$HOME/.local/share/plasma/desktoptheme/"

if [ -d "$REPO_DIR/themes/aurorae/NexusTwilight" ]; then
    record_path ".local/share/aurorae/themes/NexusTwilight"
    run_cmd rm -rf "$HOME/.local/share/aurorae/themes/NexusTwilight"
    run_cmd cp -r "$REPO_DIR/themes/aurorae/NexusTwilight" "$HOME/.local/share/aurorae/themes/"
fi

record_path ".config/panel-colorizer/presets/ObsidianGlassTopBar"
run_cmd rm -rf "$HOME/.config/panel-colorizer/presets/ObsidianGlassTopBar"
run_cmd cp -r "$REPO_DIR/panel-colorizer/ObsidianGlassTopBar" "$HOME/.config/panel-colorizer/presets/"

record_path "Pictures/Wallpapers/twilight-alpine-wallpaper.png"
run_cmd cp -f "$REPO_DIR/wallpapers/twilight-alpine-wallpaper.png" "$HOME/Pictures/Wallpapers/"

for wp in "$REPO_DIR/wallpapers/dynamic/"*.png; do
    [ -e "$wp" ] || continue
    wp_name="$(basename "$wp")"
    record_path "Pictures/Wallpapers/dynamic/$wp_name"
    run_cmd cp -f "$wp" "$HOME/Pictures/Wallpapers/dynamic/$wp_name"
done

# 2. Install custom plasmoids and substitute placeholders
for p in "$REPO_DIR/plasmoids/"*; do
    [ -d "$p" ] || continue
    name="$(basename "$p")"
    record_path ".local/share/plasma/plasmoids/$name"
    run_cmd rm -rf "$HOME/.local/share/plasma/plasmoids/$name"
    run_cmd cp -r "$p" "$HOME/.local/share/plasma/plasmoids/$name"
    substitute_placeholders "$HOME/.local/share/plasma/plasmoids/$name"
done
if [ "$DRY_RUN" -eq 0 ]; then
    chmod +x "$HOME/.local/share/plasma/plasmoids/org.twilight.alpine.mediamini/contents/scripts/"*.py 2>/dev/null || true
else
    printf '[dry-run] chmod +x %s/.local/share/plasma/plasmoids/org.twilight.alpine.mediamini/contents/scripts/*.py\n' "$HOME"
fi

# 3. Shared weather config (preserved across reinstalls)
write_default_weather_config

# 4. Opt-in lock screen shell override (records installed Plasma version)
if [ "$WITH_LOCKSCREEN" -eq 1 ]; then
    SHELL_DST="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
    VER_FILE="$SHELL_DST/.twilight-plasma-version"
    PLASMA_VER="unknown"
    if command -v plasmashell >/dev/null 2>&1; then
        detected_ver="$(plasmashell --version 2>/dev/null | awk '{print $2}' || true)"
        [ -n "$detected_ver" ] && PLASMA_VER="$detected_ver"
    fi
    if [ -f "$VER_FILE" ]; then
        prev_ver="$(cat "$VER_FILE")"
        if [ "$prev_ver" != "$PLASMA_VER" ]; then
            printf 'Notice: refreshing lock screen override from Plasma %s to %s.\n' "$prev_ver" "$PLASMA_VER"
        fi
    fi
    record_path ".local/share/plasma/shells/org.kde.plasma.desktop"
    run_cmd rm -rf "$SHELL_DST"
    run_cmd mkdir -p "$SHELL_DST"
    run_cmd cp -r /usr/share/plasma/shells/org.kde.plasma.desktop/. "$SHELL_DST/"
    for lf in "$REPO_DIR/lockscreen/"*; do
        [ -e "$lf" ] || continue
        run_cmd cp -f "$lf" "$SHELL_DST/contents/lockscreen/"
    done
    substitute_placeholders "$SHELL_DST/contents/lockscreen/LockScreenUi.qml"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] record Plasma version %s -> %s\n' "$PLASMA_VER" "$VER_FILE"
    else
        printf '%s\n' "$PLASMA_VER" > "$VER_FILE"
        printf '%s\n' "$PLASMA_VER" > "$BACKUP_DIR/lockscreen-plasma-version"
    fi
fi

# 5. Optional Alt+Space Spotlight (replaces KRunner desktop typing)
if [ "$WITH_SPOTLIGHT" -eq 1 ]; then
    run_cmd mkdir -p "$HOME/.config/systemd/user" \
                     "$HOME/.local/share/applications" \
                     "$HOME/.local/share/dbus-1/services"

    record_path ".local/share/nexus-spotlight"
    run_cmd rm -rf "$HOME/.local/share/nexus-spotlight"
    run_cmd cp -r "$REPO_DIR/spotlight" "$HOME/.local/share/nexus-spotlight"
    if [ "$DRY_RUN" -eq 0 ]; then
        rm -f "$HOME/.local/share/nexus-spotlight/"*.in
    else
        printf '[dry-run] rm -f %s/.local/share/nexus-spotlight/*.in\n' "$HOME"
    fi
    substitute_placeholders "$HOME/.local/share/nexus-spotlight/spotlight.qml"
    substitute_placeholders "$HOME/.local/share/nexus-spotlight/spotlight.py"

    record_path ".config/systemd/user/nexus-spotlight.service"
    render_template "$REPO_DIR/spotlight/nexus-spotlight.service.in" "$HOME/.config/systemd/user/nexus-spotlight.service"

    record_path ".local/share/dbus-1/services/org.kde.krunner.service"
    render_template "$REPO_DIR/spotlight/org.kde.krunner.service.in" "$HOME/.local/share/dbus-1/services/org.kde.krunner.service"

    record_path ".local/share/applications/nexus-spotlight.desktop"
    run_cmd cp -f "$REPO_DIR/spotlight/nexus-spotlight.desktop.in" "$HOME/.local/share/applications/nexus-spotlight.desktop"

    if command -v systemctl >/dev/null 2>&1; then
        run_cmd systemctl --user mask plasma-krunner.service || true
        run_cmd systemctl --user daemon-reload || true
        run_cmd systemctl --user enable --now nexus-spotlight.service || true
    fi
fi

# 6. Optional dynamic wallpaper timer
if [ "$WITH_DYNAMIC_WP" -eq 1 ]; then
    run_cmd mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"

    record_path ".local/bin/twilight-wallpaper.sh"
    run_cmd cp -f "$REPO_DIR/scripts/twilight-wallpaper.sh" "$HOME/.local/bin/twilight-wallpaper.sh"
    run_cmd chmod +x "$HOME/.local/bin/twilight-wallpaper.sh"

    record_path ".config/systemd/user/twilight-wallpaper.service"
    render_template "$REPO_DIR/scripts/twilight-wallpaper.service.in" "$HOME/.config/systemd/user/twilight-wallpaper.service"

    record_path ".config/systemd/user/twilight-wallpaper.timer"
    run_cmd cp -f "$REPO_DIR/scripts/twilight-wallpaper.timer" "$HOME/.config/systemd/user/twilight-wallpaper.timer"

    if command -v systemctl >/dev/null 2>&1; then
        run_cmd systemctl --user daemon-reload || true
        run_cmd systemctl --user enable --now twilight-wallpaper.timer || true
    fi
fi

# 7. Optional app configs (kitty, fastfetch, gtk-4.0, dolphin)
if [ "$WITH_CONFIGS" -eq 1 ]; then
    run_cmd mkdir -p "$HOME/.config/kitty" "$HOME/.config/fastfetch" "$HOME/.config/gtk-4.0"

    record_path ".config/kitty/kitty.conf"
    run_cmd cp -f "$REPO_DIR/configs/kitty/kitty.conf" "$HOME/.config/kitty/kitty.conf"

    record_path ".config/fastfetch/config.jsonc"
    run_cmd cp -f "$REPO_DIR/configs/fastfetch/config.jsonc" "$HOME/.config/fastfetch/config.jsonc"

    record_path ".config/fastfetch/arch.txt"
    run_cmd cp -f "$REPO_DIR/configs/fastfetch/arch.txt" "$HOME/.config/fastfetch/arch.txt"

    record_path ".config/gtk-4.0/colors.css"
    run_cmd cp -f "$REPO_DIR/configs/gtk-4.0/colors.css" "$HOME/.config/gtk-4.0/colors.css"

    record_path ".config/dolphinrc"
    run_cmd kwriteconfig6 --file dolphinrc --group General --key RememberOpenedTabs true
    run_cmd kwriteconfig6 --file dolphinrc --group General --key ShowFullPath false
fi

# 8. Apply Plasma theme, notifications, KWin, and lock screen config
for cfg_rel in ".config/kdeglobals" ".config/plasmarc" ".config/kwinrc" \
    ".config/plasmanotifyrc" ".config/kscreenlockerrc" \
    ".config/plasmashellrc" ".config/plasma-org.kde.plasma.desktop-appletsrc"; do
    record_path "$cfg_rel"
done

run_cmd kwriteconfig6 --file kdeglobals --group General --key ColorScheme ObsidianGlass
run_cmd kwriteconfig6 --file plasmarc --group Theme --key name ObsidianGlass
run_cmd kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae.v2
run_cmd kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme __aurorae__svg__NexusTwilight
run_cmd kwriteconfig6 --file kwinrc --group TabBox --key LayoutName thumbnail_grid
run_cmd kwriteconfig6 --file kwinrc --group Round-Corners --key Size 14
run_cmd kwriteconfig6 --file kwinrc --group Round-Corners --key ActiveOutlineAlpha 90
run_cmd kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineAlpha 18
run_cmd kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurDocks false
run_cmd kwriteconfig6 --file plasmanotifyrc --group Notifications --key PopupPosition TopRight
run_cmd kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key alwaysShowClock true
run_cmd kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key hideClockWhenIdle false
run_cmd kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "$HOME/Pictures/Wallpapers/twilight-alpine-wallpaper.png"
run_cmd kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key PreviewImage "$HOME/Pictures/Wallpapers/twilight-alpine-wallpaper.png"

if [ -d "$HOME/.local/share/icons/Papirus-Dark" ] || [ -d /usr/share/icons/Papirus-Dark ]; then
    run_cmd kwriteconfig6 --file kdeglobals --group Icons --key Theme Papirus-Dark
fi

# 9. Optional SDDM theme installation (separate drop-in, never overwrites kde_settings.conf)
if [ "$WITH_SDDM" -eq 1 ]; then
    run_cmd sudo mkdir -p /etc/sddm.conf.d /usr/share/sddm/themes
    run_cmd sudo rm -rf "$SDDM_THEME_DST"
    run_cmd sudo cp -r "$REPO_DIR/sddm/twilight-alpine" /usr/share/sddm/themes/
    write_sddm_dropin
    if [ "$DRY_RUN" -eq 0 ]; then
        printf '1\n' > "$BACKUP_DIR/sddm-installed"
    else
        printf '[dry-run] record %s/sddm-installed\n' "$BACKUP_DIR"
    fi
    printf 'SDDM theme installed: twilight-alpine (drop-in: %s)\n' "$SDDM_DROPIN"
fi

# 10. Rebuild caches and reload Plasma / KWin
if [ "$DRY_RUN" -eq 0 ]; then
    rm -f "$HOME/.cache/icon-cache.kcache"
else
    printf '[dry-run] rm -f %s/.cache/icon-cache.kcache\n' "$HOME"
fi
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    run_cmd kbuildsycoca6 --noincremental || true
fi
run_cmd qdbus6 org.kde.KWin /KWin reconfigure || true
if command -v systemctl >/dev/null 2>&1; then
    run_cmd systemctl --user restart plasma-plasmashell.service || true
fi

printf '\n'
if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Dry run complete. No files were modified.\n'
else
    printf 'Done! Add the Twilight widgets to your top panel, bottom dock, and desktop in Edit Mode.\n'
    printf 'Weather coordinates: %s\n' "$WEATHER_CFG"
    if [ "$WITH_LOCKSCREEN" -eq 0 ]; then
        printf 'Lock screen override skipped (pass --with-lockscreen to install it).\n'
    fi
    printf 'To revert, run ./uninstall.sh\n'
fi
