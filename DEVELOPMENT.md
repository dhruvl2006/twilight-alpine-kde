# Development Workflow

This repository is the clean, public source of truth for Twilight Alpine KDE. Make changes here first, deploy them to your live desktop with `scripts/sync-to-live.sh`, and keep machine-specific overrides outside git.

## Directory Layout

- `plasmoids/org.twilight.alpine.*` - Top bar (`brand`, `workspace`, `mediamini`), bottom dock (`dock`), and desktop widgets (`clock`, `hero`, `focus`, `media`, `system`).
- `lockscreen/` - Custom Plasma 6.8 lock screen QML and fingerprint icon (copied into `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/`).
- `spotlight/` - `Alt+Space` Spotlight launcher (`spotlight.py`, `spotlight.qml`, and `.in` unit/desktop templates).
- `sddm/twilight-alpine/` - Matching Qt6 SDDM login theme.
- `themes/` - `ObsidianGlass` color scheme and Plasma desktop theme, plus `NexusTwilight` Aurorae decoration.
- `panel-colorizer/ObsidianGlassTopBar/` - Top panel preset (`thickness=48`, flush bottom edge).
- `configs/` - `kitty`, `fastfetch`, and `gtk-4.0/colors.css`.
- `scripts/` - `twilight-wallpaper.sh` dynamic wallpaper timer and `sync-to-live.sh` dev deployer.

## Deploy Changes Live

```bash
# Deploy a single plasmoid and restart plasmashell
./scripts/sync-to-live.sh --only workspace

# Deploy Spotlight and restart nexus-spotlight.service
./scripts/sync-to-live.sh --only spotlight

# Deploy everything (preview first with --dry-run)
./scripts/sync-to-live.sh --dry-run
./scripts/sync-to-live.sh
```

Other `--only` targets: `plasmoids`, `dock`, `mediamini`, `brand`, `hero`, `clock`, `focus`, `system`, `media`, `lockscreen`, `themes`, `sddm`, `configs`, `wallpaper-script`. Pass `--no-restart` when batching multiple edits.

## Local Personal Overrides (Outside Git)

To keep your name, weather coordinates, custom icons, or extra pinned apps out of the public repo, store them in:

- `~/.config/twilight-alpine/local.env` (optional shell variables sourced by `sync-to-live.sh`):
  - `PLASMOID_PREFIX` (defaults to `org.twilight.alpine`)
  - `USER_DISPLAY` (defaults to your GECOS / login name)
  - `SDDM_STAGE_DIR` (defaults to `$HOME/twilight-sddm/twilight-alpine`)
  - `SKIP_FASTFETCH=1` (keep a custom local `fastfetch/config.jsonc`)
- `~/.config/twilight-alpine/post-sync.py` (optional Python hook invoked as `post-sync.py <target> <prefix>` after each sync to reapply local customizations).

## Quick Checks Before Committing

```bash
bash -n install.sh uninstall.sh scripts/sync-to-live.sh scripts/twilight-wallpaper.sh
python3 -m py_compile spotlight/spotlight.py plasmoids/org.twilight.alpine.mediamini/contents/scripts/*.py
rm -rf spotlight/__pycache__ plasmoids/org.twilight.alpine.mediamini/contents/scripts/__pycache__
git diff --stat
```

Also verify no personal paths, names, coordinates, or private app IDs slipped into tracked files.

## Testing Lock Screen and SDDM

```bash
/usr/lib/kscreenlocker_greet --testing
sddm-greeter-qt6 --test-mode --theme "$HOME/twilight-sddm/twilight-alpine"
```
