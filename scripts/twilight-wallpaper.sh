#!/bin/bash
HOUR=$(date +%H)
HOUR=$((10#$HOUR))
if [ "$HOUR" -ge 5 ] && [ "$HOUR" -lt 12 ]; then
    WP="$HOME/Pictures/Wallpapers/dynamic/morning.png"
elif [ "$HOUR" -ge 12 ] && [ "$HOUR" -lt 19 ]; then
    WP="$HOME/Pictures/Wallpapers/dynamic/afternoon.png"
else
    WP="$HOME/Pictures/Wallpapers/dynamic/night.png"
fi

[ -f "$WP" ] || exit 0

# Keep lock screen wallpaper in sync (only write when changed)
CUR_LOCK=$(kreadconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image 2>/dev/null || true)
if [ "$CUR_LOCK" != "$WP" ]; then
    kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "$WP" 2>/dev/null || true
    kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key PreviewImage "$WP" 2>/dev/null || true
fi

# Wait up to 30s for plasmashell D-Bus to become ready (handles boot & resume races)
READY=0
for _ in $(seq 1 30); do
    if qdbus6 org.kde.plasmashell /PlasmaShell org.freedesktop.DBus.Peer.Ping >/dev/null 2>&1; then
        READY=1
        break
    fi
    sleep 1
done
[ "$READY" -eq 1 ] || exit 0

# Update active desktop wallpapers seamlessly only when changed (no Plasma restart)
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
var target = 'file://$WP';
var allDesktops = desktops();
for (var i = 0; i < allDesktops.length; i++) {
    var d = allDesktops[i];
    if (d.wallpaperPlugin !== 'org.kde.image') {
        d.wallpaperPlugin = 'org.kde.image';
    }
    d.currentConfigGroup = ['Wallpaper', 'org.kde.image', 'General'];
    if (d.readConfig('Image') !== target) {
        d.writeConfig('Image', target);
    }
}
" >/dev/null 2>&1 || true
