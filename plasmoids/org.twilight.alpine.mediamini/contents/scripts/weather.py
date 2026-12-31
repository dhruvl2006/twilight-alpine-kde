#!/usr/bin/env python3
import json, os, sys, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from weather_config import load_coordinates

try:
    lat, lon = load_coordinates()
    url = f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}&current=temperature_2m,is_day"
    req = urllib.request.urlopen(url, timeout=3)
    d = json.loads(req.read().decode())
    cur = d.get("current", {})
    temp = int(round(cur.get("temperature_2m", 22)))
    print(f"{temp}°C")
except Exception:
    print("22°C")
