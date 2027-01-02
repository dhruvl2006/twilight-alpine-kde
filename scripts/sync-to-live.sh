#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCAL_ENV="$HOME/.config/twilight-alpine/local.env"
POST_SYNC_PY="$HOME/.config/twilight-alpine/post-sync.py"

if [ -f "$LOCAL_ENV" ]; then
    # shellcheck disable=SC1090
    source "$LOCAL_ENV"
fi

PLASMOID_PREFIX="${PLASMOID_PREFIX:-org.twilight.alpine}"
USER_DISPLAY="${USER_DISPLAY:-$(getent passwd "$USER" | cut -d: -f5 | cut -d, -f1)}"
USER_DISPLAY="${USER_DISPLAY:-${USER^}}"
SDDM_STAGE_DIR="${SDDM_STAGE_DIR:-$HOME/twilight-sddm/twilight-alpine}"
SKIP_FASTFETCH="${SKIP_FASTFETCH:-0}"

TARGET="all"
RESTART=1
DRY_RUN=0
WITH_CONFIGS=1

usage() {
    cat <<EOF
Usage: ./scripts/sync-to-live.sh [options]

Deploy changes from this repo directly to your live KDE Plasma environment.
Optional personal overrides are read from:
  \$HOME/.config/twilight-alpine/local.env
  \$HOME/.config/twilight-alpine/post-sync.py

Options:
  --only <part>    all, plasmoids, workspace, dock, mediamini, brand, hero,
                   clock, focus, system, media, lockscreen, spotlight,
                   themes, sddm, configs, wallpaper-script
  --no-restart     Do not restart plasmashell or nexus-spotlight.service
  --no-configs     Skip kitty, fastfetch, and gtk-4.0 configs
  --dry-run        Print actions without modifying live files
  -h, --help       Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --only) TARGET="${2:?Missing value for --only}"; shift 2 ;;
        --no-restart) RESTART=0; shift ;;
        --no-configs) WITH_CONFIGS=0; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

substitute_tree() {
    local dst="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] substitute placeholders in $dst (prefix=$PLASMOID_PREFIX)"
        return
    fi
    python3 - "$dst" "$HOME" "$USER_DISPLAY" "$PLASMOID_PREFIX" <<'PY'
import pathlib, sys
dst = pathlib.Path(sys.argv[1])
home, user_display, prefix = sys.argv[2], sys.argv[3], sys.argv[4]
esc_prefix = prefix.replace(".", r"\.")
for f in dst.rglob("*"):
    if f.is_file() and f.suffix in {".qml", ".py", ".json", ".sh"}:
        txt = f.read_text(encoding="utf-8")
        new = (
            txt.replace("__HOME__", home)
               .replace("__USER_DISPLAY__", user_display)
               .replace("org.twilight.alpine.", prefix + ".")
               .replace(r"org\.twilight\.alpine\.", esc_prefix + r"\.")
        )
        if new != txt:
            f.write_text(new, encoding="utf-8")
PY
}

sync_plasmoid() {
    local suf="$1"
    local src="$REPO_DIR/plasmoids/org.twilight.alpine.$suf"
    local dst="$HOME/.local/share/plasma/plasmoids/${PLASMOID_PREFIX}.$suf"
    if [ ! -d "$src" ]; then
        echo "Unknown plasmoid: $suf" >&2
        exit 1
    fi
    echo "Syncing plasmoid: $suf -> $dst"
    run rm -rf "$dst"
    run cp -r "$src" "$dst"
    substitute_tree "$dst"
    if [ "$DRY_RUN" -eq 0 ] && [ -d "$dst/contents/scripts" ]; then
        chmod +x "$dst/contents/scripts/"*.py 2>/dev/null || true
    fi
}

sync_lockscreen() {
    local shell_dst="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
    local dst="$shell_dst/contents/lockscreen"
    echo "Syncing lockscreen -> $dst"
    if [ ! -d "$shell_dst" ] && [ -d /usr/share/plasma/shells/org.kde.plasma.desktop ]; then
        run mkdir -p "$shell_dst"
        run cp -r /usr/share/plasma/shells/org.kde.plasma.desktop/. "$shell_dst/"
    fi
    run mkdir -p "$dst"
    for f in "$REPO_DIR/lockscreen/"*; do
        run cp -f "$f" "$dst/"
    done
    substitute_tree "$dst"
}

sync_spotlight() {
    local dst="$HOME/.local/share/nexus-spotlight"
    echo "Syncing spotlight -> $dst"
    run mkdir -p "$dst"
    for f in "$REPO_DIR/spotlight/"*; do
        case "$f" in
            *.in) continue ;;
            *) run cp -rf "$f" "$dst/" ;;
        esac
    done
    substitute_tree "$dst"
}

sync_themes() {
    echo "Syncing themes & panel-colorizer preset"
    run mkdir -p "$HOME/.local/share/color-schemes" \
                 "$HOME/.local/share/plasma/desktoptheme" \
                 "$HOME/.local/share/aurorae/themes" \
                 "$HOME/.config/panel-colorizer/presets"
    run cp -f "$REPO_DIR/themes/color-schemes/ObsidianGlass.colors" "$HOME/.local/share/color-schemes/"
    run rm -rf "$HOME/.local/share/plasma/desktoptheme/ObsidianGlass"
    run cp -r "$REPO_DIR/themes/desktoptheme/ObsidianGlass" "$HOME/.local/share/plasma/desktoptheme/"
    if [ -d "$REPO_DIR/themes/aurorae/NexusTwilight" ]; then
        run rm -rf "$HOME/.local/share/aurorae/themes/NexusTwilight"
        run cp -r "$REPO_DIR/themes/aurorae/NexusTwilight" "$HOME/.local/share/aurorae/themes/"
    fi
    run rm -rf "$HOME/.config/panel-colorizer/presets/ObsidianGlassTopBar"
    run cp -r "$REPO_DIR/panel-colorizer/ObsidianGlassTopBar" "$HOME/.config/panel-colorizer/presets/"
}

sync_sddm() {
    echo "Syncing SDDM staging dir -> $SDDM_STAGE_DIR"
    run mkdir -p "$SDDM_STAGE_DIR"
    for f in "$REPO_DIR/sddm/twilight-alpine/"*; do
        run cp -rf "$f" "$SDDM_STAGE_DIR/"
    done
}

sync_configs() {
    [ "$WITH_CONFIGS" -eq 1 ] || return 0
    echo "Syncing app configs (kitty, gtk-4.0$([ "$SKIP_FASTFETCH" -eq 0 ] && echo ', fastfetch' || true))"
    run mkdir -p "$HOME/.config/kitty" "$HOME/.config/gtk-4.0"
    run cp -f "$REPO_DIR/configs/kitty/kitty.conf" "$HOME/.config/kitty/kitty.conf"
    run cp -f "$REPO_DIR/configs/gtk-4.0/colors.css" "$HOME/.config/gtk-4.0/colors.css"
    if [ "$SKIP_FASTFETCH" -eq 0 ]; then
        run mkdir -p "$HOME/.config/fastfetch"
        run cp -f "$REPO_DIR/configs/fastfetch/config.jsonc" "$HOME/.config/fastfetch/config.jsonc"
        run cp -f "$REPO_DIR/configs/fastfetch/arch.txt" "$HOME/.config/fastfetch/arch.txt"
    fi
}

sync_wallpaper_script() {
    echo "Syncing twilight-wallpaper.sh & systemd units -> $HOME/.local/bin / $HOME/.config/systemd/user"
    run mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"
    run cp -f "$REPO_DIR/scripts/twilight-wallpaper.sh" "$HOME/.local/bin/twilight-wallpaper.sh"
    run chmod +x "$HOME/.local/bin/twilight-wallpaper.sh"
    if [ "$DRY_RUN" -eq 0 ]; then
        sed "s|__HOME__|$HOME|g" "$REPO_DIR/scripts/twilight-wallpaper.service.in" > "$HOME/.config/systemd/user/twilight-wallpaper.service"
    else
        echo "[dry-run] render $REPO_DIR/scripts/twilight-wallpaper.service.in -> $HOME/.config/systemd/user/twilight-wallpaper.service"
    fi
    run cp -f "$REPO_DIR/scripts/twilight-wallpaper.timer" "$HOME/.config/systemd/user/twilight-wallpaper.timer"
    if command -v systemctl >/dev/null 2>&1; then
        run systemctl --user daemon-reload || true
        run systemctl --user restart twilight-wallpaper.timer || true
        run systemctl --user start twilight-wallpaper.service || true
    fi
}

RESTART_PLASMA=0
RESTART_SPOTLIGHT=0

case "$TARGET" in
    all)
        for p in "$REPO_DIR/plasmoids/"*; do
            sync_plasmoid "$(basename "$p" | sed 's/^org\.twilight\.alpine\.//')"
        done
        sync_lockscreen
        sync_spotlight
        sync_themes
        sync_sddm
        sync_configs
        sync_wallpaper_script
        RESTART_PLASMA=1
        RESTART_SPOTLIGHT=1
        ;;
    plasmoids)
        for p in "$REPO_DIR/plasmoids/"*; do
            sync_plasmoid "$(basename "$p" | sed 's/^org\.twilight\.alpine\.//')"
        done
        RESTART_PLASMA=1
        ;;
    workspace|dock|mediamini|brand|hero|clock|focus|system|media)
        sync_plasmoid "$TARGET"
        RESTART_PLASMA=1
        ;;
    lockscreen) sync_lockscreen ;;
    spotlight) sync_spotlight; RESTART_SPOTLIGHT=1 ;;
    themes) sync_themes; RESTART_PLASMA=1 ;;
    sddm) sync_sddm ;;
    configs) sync_configs ;;
    wallpaper-script) sync_wallpaper_script ;;
    *) echo "Unknown target: $TARGET" >&2; usage; exit 1 ;;
esac

if [ -f "$POST_SYNC_PY" ]; then
    echo "Applying local overrides from $POST_SYNC_PY"
    run python3 "$POST_SYNC_PY" "$TARGET" "$PLASMOID_PREFIX"
fi

if [ "$RESTART" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
    if [ "$RESTART_SPOTLIGHT" -eq 1 ]; then
        systemctl --user restart nexus-spotlight.service 2>/dev/null || true
    fi
    if [ "$RESTART_PLASMA" -eq 1 ]; then
        qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
        systemctl --user restart plasma-plasmashell.service 2>/dev/null || true
    fi
fi

echo "Sync complete ($TARGET)."
