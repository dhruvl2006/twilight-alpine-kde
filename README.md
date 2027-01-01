# Twilight Alpine KDE

A calm, minimal, obsidian-and-lavender desktop environment for **KDE Plasma 6 (Wayland)** (tested on Plasma 6.8.4) with a floating borderless frosted dock, frameless editorial desktop widgets, a custom flat `Alt+Space` Spotlight launcher, dynamic time-of-day wallpapers, and matching lock screen (with live Goodix/fprintd fingerprint unlock UI) and SDDM login theme.

![Desktop](screenshots/desktop.png)

### Dock

![Dock](screenshots/dock.png)

### Custom Screens & Overlays

| Applications Launcher | Spotlight (`Alt+Space`) |
| :---: | :---: |
| ![Launcher](screenshots/launcher.png) | ![Spotlight](screenshots/spotlight.png) |

| Control Centre | Power & Battery (Block Sleep & Lock) |
| :---: | :---: |
| ![Control Centre](screenshots/control-center.png) | ![Power](screenshots/power.png) |

| Lock Screen (Idle + Fingerprint Sensor) | Lock Screen (Active Unlock) |
| :---: | :---: |
| ![Lock Screen Idle](screenshots/lockscreen-idle.png) | ![Lock Screen Active](screenshots/lockscreen-active.png) |

| Notification Toast | SDDM Login Screen |
| :---: | :---: |
| ![Notification](screenshots/notification.png) | ![SDDM](screenshots/sddm.png) |

## Features

- **Minimal Top Bar & Bento Control Centre** (`org.twilight.alpine.brand`, `workspace`, `mediamini`): Borderless hover/active underline indicators, custom Applications launcher (`Meta` / `Alt+F1`) with floating freeform icons, optically centered desktop pager (`01 · Core`) with hover-fade `−` / `+` and right-click add/remove workspace controls, unified right bar (live MPRIS media trio, weather, Wi-Fi, live mic indicator, volume, battery with **Keep Awake** inhibit toggle, KDE Connect, notifications, clipboard with live image/URL previews, clock), and a borderless ObsidianGlass bento Control Centre with live `KUser` header, grouped Wi-Fi / Bluetooth card, interactive sub-views (Sound & Mic mixer with global mute synced to hardware LEDs, Networks, Bluetooth, Display & Night Light preview, reactive `PowerProfilesControl`, interactive notifications, KDE Connect), high-contrast Pearl Mist capsule sliders, and an ambient album-art `Mpris2Model` music deck with scrubber, Shuffle/Repeat drawer, and multi-player switcher.
- **Borderless Frosted Dock** (`org.twilight.alpine.dock`): Smooth vsync-locked magnification, pre-rasterized GPU scaling, Trash slot, active indicator dots, and native KWin blur mask clipped tightly to the rounded pill via `panelcolorizer`.
- **Frameless Twilight Desktop Widgets** (`hero`, `clock`, `focus`, `media`, `system`): `140px` / `128px` `Noto Serif Display` Light clock, time-of-day greeting with clickable subtitle, persistent focus list, native `Mpris2Model` floating media widget with rounded artwork, drag scrubber, equalizer, multi-player switcher dots, and hover-revealed ambient artwork wash + Shuffle/Repeat, and hairline CPU/RAM/SSD monitors.
- **Custom Flat Spotlight** (`Alt+Space` + desktop typing via `org.kde.krunner`): Lightweight Python + PyQt6/QML command palette with zero gradients and instant fuzzy ranking.
- **Lock Screen & Fingerprint UI**: Mirrors the desktop with frosted alpine blur, serif clock, flat pill password field, matching ambient `Mpris2Model` media deck (scrubber, equalizer, multi-player dots), and a breathing lavender fingerprint indicator wired to `ScreenLocker.Authenticator.Fingerprint`.
- **SDDM Login Theme**: Matching Qt6 login screen (`sddm/twilight-alpine/`).
- **Dynamic Time-of-Day Wallpapers**: Subtle `morning.png`, `afternoon.png`, and `night.png` variants rotated via a 30-minute systemd user timer without restarting Plasma.
- **Matching App Configs**: `kitty`, `fastfetch`, `gtk-4.0/colors.css`, `dolphinrc`, KWin `thumbnail_grid` Alt+Tab, and softened `ObsidianGlass` dialog borders.

## Dependencies

Arch Linux packages (adapt names for Fedora/Debian/NixOS):

```bash
# Required
sudo pacman -S plasma-desktop kscreenlocker qt6-declarative qt6-5compat python-pyqt6 \
    playerctl power-profiles-daemon noto-fonts noto-fonts-emoji papirus-icon-theme

# Recommended for full visuals (AUR / third-party)
yay -S plasma6-applets-panel-colorizer kwin-effect-rounded-corners-git \
    kwin-effects-better-blur-dx papirus-folders-catppuccin-git
```

Recommended fonts:
- `Adwaita Sans` / `Adwaita Mono`
- `Noto Serif Display`
- `JetBrains Mono` (for Kitty)

Apply Catppuccin Mocha Mauve folders after installing `papirus-folders-catppuccin-git`:
```bash
papirus-folders -C cat-mocha-mauve --theme Papirus-Dark
```

## Install

```bash
git clone https://github.com/dhruvl2006/twilight-alpine-kde.git
cd twilight-alpine-kde
chmod +x install.sh uninstall.sh
./install.sh --dry-run   # preview every change without modifying files
./install.sh
```

Before modifying anything, `install.sh` checks required commands and Python modules (`python3`, `kwriteconfig6`, `qdbus6`, `playerctl`, plus `gdbus` and `PyQt6` for Spotlight, and `sudo` for `--with-sddm`) and exits with a list of anything missing.

Useful flags:
- `--yes` skip confirmation prompt
- `--dry-run` print planned actions without creating backups or changing files
- `--with-lockscreen` opt in to the custom Plasma lock screen override (copies `/usr/share/plasma/shells/org.kde.plasma.desktop` into `~/.local/share/plasma/shells/org.kde.plasma.desktop` and records the Plasma version in `.twilight-plasma-version`)
- `--with-sddm` copy the SDDM theme to `/usr/share/sddm/themes/twilight-alpine` and write `/etc/sddm.conf.d/99-twilight-alpine.conf` (creates `/etc/sddm.conf.d` if needed, leaves `kde_settings.conf` untouched, requires `sudo`)
- `--no-spotlight` keep stock KDE KRunner
- `--no-dynamic-wallpaper` skip the 30-minute wallpaper timer
- `--no-configs` skip `kitty`, `fastfetch`, `gtk-4.0`, and `dolphinrc` tweaks

Backups are stored once in `~/.cache/twilight-alpine-backup-*` (including `kdeglobals`, `plasmarc`, `kwinrc`, `plasmashellrc`, `plasma-org.kde.plasma.desktop-appletsrc`, `kscreenlockerrc`, `plasmanotifyrc`, `dolphinrc`, `kitty.conf`, `fastfetch/config.jsonc`, `fastfetch/arch.txt`, and `gtk-4.0/colors.css`). Reinstalling reuses the original pre-theme backup (and converts legacy first-release backups to the v2 manifest) so already-themed files never replace it, and files that did not exist before install are tracked in `created.list`.

After installing:
1. Enter Plasma **Edit Mode** to add `Twilight Launcher`, `Twilight Workspace`, `Twilight Top Bar`, and `Twilight Dock` to your panels, and place `Twilight Clock`, `Twilight Greeting`, `Twilight Focus`, `Twilight Media`, and `Twilight System` on your desktop.
2. In `Panel Colorizer`, select the `ObsidianGlassTopBar` preset on the top panel (`thickness=48`, `margin.bottom=0`).
3. Set your weather coordinates in `~/.config/twilight-alpine/weather.json` (`latitude` and `longitude`). All weather scripts (`status.py`, `light_status.py`, and `weather.py`) read this file, and reinstalls keep it unchanged.

### Lock Screen Upgrades & Removal

Because `--with-lockscreen` copies the host Plasma shell directory locally, it can go stale after a KDE Plasma upgrade:
- **Refresh after an upgrade:** `./install.sh --with-lockscreen` (warns when `.twilight-plasma-version` differs from the installed `plasmashell --version` and copies the updated host shell).
- **Remove only the lock screen override:** `rm -rf ~/.local/share/plasma/shells/org.kde.plasma.desktop` (reverts to the system lock screen immediately on next lock).

## Uninstall

```bash
./uninstall.sh
```

Removes every path recorded in `created.list` (files/directories that did not exist before install), restores the original pre-theme backup, unmasks `plasma-krunner.service`, and removes `/etc/sddm.conf.d/99-twilight-alpine.conf` plus `/usr/share/sddm/themes/twilight-alpine` if installed with `--with-sddm` (leaving `kde_settings.conf` untouched). Because those config files are restored wholesale from the pre-theme backup, uninstalling also reverts any later edits made to them after installing (including panel, widget, and wallpaper changes in `plasmashellrc` and `plasma-org.kde.plasma.desktop-appletsrc`).

## Local Development

See [DEVELOPMENT.md](DEVELOPMENT.md) to edit directly inside this repo and deploy live with `./scripts/sync-to-live.sh` while keeping personal overrides outside git.

## License & Credits

- Original QML, Python, shell scripts, and themes: **MIT License** (see [LICENSE](LICENSE)).
- Lock screen files derive from KDE Plasma's `org.kde.plasma.desktop` lock screen: **GPL-2.0-or-later** (see [LICENSES-THIRD-PARTY.md](LICENSES-THIRD-PARTY.md)).
- Third-party ecosystem tools referenced (not bundled): `Papirus`, `catppuccin/papirus-folders`, `plasma-panel-colorizer`, `better-blur-dx`, and `ShapeCorners`.
