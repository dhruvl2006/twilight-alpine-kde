#!/usr/bin/env python3
import json, urllib.request
try:
    url = "https://api.open-meteo.com/v1/forecast?latitude=0.0&longitude=0.0&current=temperature_2m,is_day"
    req = urllib.request.urlopen(url, timeout=3)
    d = json.loads(req.read().decode())
    cur = d.get("current", {})
    temp = int(round(cur.get("temperature_2m", 22)))
    print(f"{temp}°C")
except Exception:
    print("22°C")
