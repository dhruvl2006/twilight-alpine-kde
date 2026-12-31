#!/usr/bin/env python3
import configparser, glob, json, os

dirs = [
    os.path.expanduser("~/.local/share/applications"),
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
]

def map_category(cats_raw):
    c = cats_raw.lower()
    if any(k in c for k in ("development", "ide", "programming", "debugger")):
        return "Development"
    if any(k in c for k in ("network", "webbrowser", "email", "chat", "instantmessaging")):
        return "Internet"
    if any(k in c for k in ("audiovideo", "audio", "video", "music", "player", "graphics")):
        return "Media"
    if "game" in c:
        return "Games"
    if any(k in c for k in ("office", "wordprocessor", "spreadsheet", "presentation", "education")):
        return "Office"
    if any(k in c for k in ("system", "settings", "monitor", "terminalemulator", "packagemanager")):
        return "System"
    return "Utilities"

seen = set()
apps = []
for d in dirs:
    for p in sorted(glob.glob(os.path.join(d, "*.desktop"))):
        try:
            cp = configparser.ConfigParser(interpolation=None)
            cp.read(p, encoding="utf-8")
            if "Desktop Entry" not in cp:
                continue
            de = cp["Desktop Entry"]
            if de.get("Type") != "Application":
                continue
            if de.get("NoDisplay", "").lower() == "true" or de.get("Hidden", "").lower() == "true":
                continue
            name = de.get("Name", "").strip()
            exec_cmd = de.get("Exec", "").strip()
            if not name or not exec_cmd:
                continue
            key = name.lower()
            if key in seen:
                continue
            seen.add(key)
            icon = de.get("Icon", "application-x-executable").strip()
            cats = de.get("Categories", "")
            comment = de.get("Comment", "") or de.get("GenericName", "")
            clean_exec = " ".join(tok for tok in exec_cmd.split() if not tok.startswith("%"))
            apps.append({
                "name": name,
                "desc": comment,
                "icon": icon,
                "cat": map_category(cats),
                "cmd": clean_exec,
                "desktop": os.path.basename(p),
                "path": p,
            })
        except Exception:
            continue

apps.sort(key=lambda x: x["name"].lower())
print(json.dumps(apps))
