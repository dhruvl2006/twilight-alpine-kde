#!/usr/bin/env python3
import json, os, sys

focus_path = os.path.expanduser("~/.local/share/nexus-focus.json")
try:
    with open(focus_path) as f:
        tasks = json.load(f)
except Exception:
    tasks = []

action = sys.argv[1] if len(sys.argv) > 1 else ""
if action == "toggle" and len(sys.argv) > 2:
    idx = int(sys.argv[2])
    if 0 <= idx < len(tasks):
        tasks[idx]["done"] = not tasks[idx]["done"]
elif action == "delete" and len(sys.argv) > 2:
    idx = int(sys.argv[2])
    if 0 <= idx < len(tasks):
        tasks.pop(idx)
elif action == "add" and len(sys.argv) > 2:
    txt = " ".join(sys.argv[2:]).strip()
    if txt:
        tasks.append({"text": txt[:60], "done": False})

with open(focus_path, "w") as f:
    json.dump(tasks, f, indent=2)
