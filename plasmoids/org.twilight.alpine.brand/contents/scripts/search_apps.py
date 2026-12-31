#!/usr/bin/env python3
import configparser, glob, json, os, sys

query = sys.argv[1].lower().strip() if len(sys.argv) > 1 else ""
dirs = [
    os.path.expanduser("~/.local/share/applications"),
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
]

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
            comment = de.get("Comment", "") or de.get("GenericName", "")
            icon = de.get("Icon", "application-x-executable").strip()
            clean_exec = " ".join(tok for tok in exec_cmd.split() if not tok.startswith("%"))
            if query:
                hay = f"{name} {comment} {os.path.basename(p)}".lower()
                if query not in hay:
                    continue
                if name.lower().startswith(query):
                    score = 0
                elif query in name.lower():
                    score = 1
                else:
                    score = 2
            else:
                score = 0
            apps.append({"name": name, "desc": comment[:46], "icon": icon, "cmd": clean_exec, "score": score})
        except Exception:
            continue

apps.sort(key=lambda x: (x["score"], x["name"].lower()))
print(json.dumps(apps[:24]))
