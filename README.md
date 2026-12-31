# Twilight Alpine KDE

A calm, minimal, obsidian-and-lavender desktop environment for **KDE Plasma 6 (Wayland)** with a floating borderless frosted dock, frameless editorial desktop widgets, a custom flat `Alt+Space` Spotlight launcher, dynamic time-of-day wallpapers, and matching lock screen (with live Goodix/fprintd fingerprint unlock UI) and SDDM login theme.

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

- **Minimal Top Bar** (`org.twilight.alpine.brand`, `workspace`, `mediamini`): Borderless hover/active underline indicators, custom Applications launcher (`Meta` / `Alt+F1`) with floating freeform icons, desktop switcher (`01 · Core`), unified right bar (media trio, weather, Wi-Fi, volume, battery with **Block Sleep & Lock** toggle, KDE Connect, notifications, clipboard with live image/URL previews, clock).
- **Borderless Frosted Dock** (`org.twilight.alpine.dock`): Smooth vsync-locked magnification, pre-rasterized GPU scaling, Trash slot, active indicator dots, and native KWin blur mask clipped tightly to the rounded pill via `panelcolorizer`.
- **Frameless Twilight Desktop Widgets** (`hero`, `clock`, `focus`, `media`, `system`): `140px` / `128px` `Noto Serif Display` Light clock, time-of-day greeting with clickable subtitle, persistent focus list, seekable MPRIS strip, and hairline CPU/RAM/SSD monitors.
- **Custom Flat Spotlight** (`Alt+Space` + desktop typing via `org.kde.krunner`): Lightweight Python + PyQt6/QML command palette with zero gradients and instant fuzzy ranking.
- **Lock Screen & Fingerprint UI**: Mirrors the desktop with frosted alpine blur, serif clock, flat pill password field, media controls, and a breathing lavender fingerprint indicator wired to `ScreenLocker.Authenticator.Fingerprint`.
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
./install.sh
```

Useful flags:
- `--yes` skip confirmation prompt
- `--with-sddm` copy and activate the matching SDDM login theme (requires `sudo`)
- `--no-spotlight` keep stock KDE KRunner
- `--no-dynamic-wallpaper` skip the 30-minute wallpaper timer
- `--no-configs` skip `kitty`, `fastfetch`, `gtk-4.0`, and `dolphinrc` tweaks

After installing:
1. Enter Plasma **Edit Mode** to add `Twilight Launcher`, `Twilight Workspace`, `Twilight Top Bar`, and `Twilight Dock` to your panels, and place `Twilight Clock`, `Twilight Greeting`, `Twilight Focus`, `Twilight Media`, and `Twilight System` on your desktop.
2. In `Panel Colorizer`, select the `ObsidianGlassTopBar` preset on the top panel (`thickness=48`, `margin.bottom=0`).
3. Set your weather coordinates in `~/.local/share/plasma/plasmoids/org.twilight.alpine.mediamini/contents/scripts/status.py` and `light_status.py` (`latitude=...&longitude=...`).

## Uninstall

```bash
./uninstall.sh
```

Restores your backed-up `~/.config/` files, removes local plasmoid/shell overrides, and unmasks `plasma-krunner.service`.

## License & Credits

- Original QML, Python, shell scripts, and themes: **MIT License** (see [LICENSE](LICENSE)).
- Lock screen files derive from KDE Plasma's `org.kde.plasma.desktop` lock screen: **GPL-2.0-or-later** (see [LICENSES-THIRD-PARTY.md](LICENSES-THIRD-PARTY.md)).
- Third-party ecosystem tools referenced (not bundled): `Papirus`, `catppuccin/papirus-folders`, `plasma-panel-colorizer`, `better-blur-dx`, and `ShapeCorners`.
