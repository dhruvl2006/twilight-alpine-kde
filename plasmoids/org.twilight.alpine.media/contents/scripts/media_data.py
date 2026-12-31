#!/usr/bin/env python3
import json, subprocess

media = {
    "status": "Stopped", "title": "Nothing Playing",
    "artist": "Start Spotify or YouTube Music", "art": "",
    "pos": 0, "len": 1, "pos_str": "0:00", "len_str": "0:00",
}
try:
    fmt = "{{status}}\t{{title}}\t{{artist}}\t{{mpris:artUrl}}\t{{position}}\t{{mpris:length}}"
    out = subprocess.check_output(
        ["playerctl", "metadata", "--format", fmt],
        text=True, stderr=subprocess.DEVNULL, timeout=0.3
    ).strip()
    parts = out.split("\t")
    if len(parts) >= 6 and parts[0] in ("Playing", "Paused"):
        raw_art = parts[3] or ""
        art = "" if any(b in raw_art.lower() for b in ("brave", "chromium", "firefox", "chrome")) else raw_art
        pos_s = max(0, int(float(parts[4])) // 1000000) if parts[4].strip().isdigit() else 0
        len_s = max(1, int(float(parts[5])) // 1000000) if parts[5].strip().isdigit() else 1
        title = (parts[1] or "Unknown Track").strip()
        artist = (parts[2] or "").strip()
        for suffix in (" | YouTube Music", " - YouTube Music", " | Spotify", " - Spotify"):
            if title.endswith(suffix):
                title = title[: -len(suffix)].strip()
                if not artist:
                    artist = suffix[3:].strip()
                break
        if not artist:
            artist = "Paused" if parts[0] == "Paused" else "Now Playing"
        media = {
            "status": parts[0],
            "title": title,
            "artist": artist,
            "art": art,
            "pos": pos_s, "len": len_s,
            "pos_str": f"{pos_s // 60}:{pos_s % 60:02d}",
            "len_str": f"{len_s // 60}:{len_s % 60:02d}",
        }
except Exception:
    pass

print(json.dumps(media))
