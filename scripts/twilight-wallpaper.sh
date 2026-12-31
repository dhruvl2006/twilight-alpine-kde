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

# Update active desktop wallpapers seamlessly (no Plasma restart)
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
var allDesktops = desktops();
for (var i = 0; i < allDesktops.length; i++) {
    var d = allDesktops[i];
    d.wallpaperPlugin = 'org.kde.image';
    d.currentConfigGroup = ['Wallpaper', 'org.kde.image', 'General'];
    d.writeConfig('Image', 'file://$WP');
}
" >/dev/null 2>&1 || true

# Keep lock screen wallpaper in sync
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "$WP" 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key PreviewImage "$WP" 2>/dev/null || true
