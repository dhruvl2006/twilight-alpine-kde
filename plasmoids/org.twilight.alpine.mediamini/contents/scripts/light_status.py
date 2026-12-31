#!/usr/bin/env python3
import glob, json, os, subprocess, sys, time, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from weather_config import load_coordinates

bat = 100
bat_status = "Full"
for bp in sorted(glob.glob("/sys/class/power_supply/BAT*")):
    try:
        with open(os.path.join(bp, "capacity")) as f:
            bat = int(f.read().strip())
        with open(os.path.join(bp, "status")) as f:
            bat_status = f.read().strip()
        break
    except Exception:
        pass

cache_file = "/tmp/nexus_weather_full_cache.json"
temp = "24°C"
need_fetch = True
if os.path.exists(cache_file):
    try:
        with open(cache_file) as f:
            c = json.load(f)
        temp = c.get("data", {}).get("temp", "24°C")
        if time.time() - c.get("ts", 0) < 1200:
            need_fetch = False
    except Exception:
        pass
if need_fetch:
    try:
        lat, lon = load_coordinates()
        url = (
            f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}"
            "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"
            "&daily=temperature_2m_max,temperature_2m_min,weather_code&forecast_days=5&timezone=auto"
        )
        d = json.loads(urllib.request.urlopen(url, timeout=2.5).read().decode())
        wmo = {0:"Clear Sky",1:"Mainly Clear",2:"Partly Cloudy",3:"Overcast",45:"Foggy",61:"Light Rain",63:"Rain",80:"Showers",95:"Storm"}
        cur = d.get("current", {})
        daily = d.get("daily", {})
        days = []
        for i in range(min(5, len(daily.get("time", [])))):
            days.append({"date": daily["time"][i][5:], "hi": int(round(daily["temperature_2m_max"][i])), "lo": int(round(daily["temperature_2m_min"][i])), "cond": wmo.get(daily["weather_code"][i], "Clear")})
        temp = f"{int(round(cur.get('temperature_2m', 24)))}°C"
        wdata = {"temp": temp, "feels": f"{int(round(cur.get('apparent_temperature', 24)))}°C", "humidity": int(round(cur.get("relative_humidity_2m", 50))), "wind": int(round(cur.get("wind_speed_10m", 8))), "cond": wmo.get(cur.get("weather_code", 0), "Clear"), "daily": days}
        with open(cache_file, "w") as f:
            json.dump({"data": wdata, "ts": time.time()}, f)
    except Exception:
        pass

mstatus = "Stopped"
try:
    mstatus = subprocess.check_output(["playerctl", "status"], text=True, stderr=subprocess.DEVNULL, timeout=0.25).strip()
except Exception:
    pass

dnd = False
try:
    out = subprocess.check_output(
        ["qdbus6", "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
         "org.freedesktop.DBus.Properties.Get", "org.freedesktop.Notifications", "Inhibited"],
        text=True, stderr=subprocess.DEVNULL, timeout=0.3
    ).strip()
    dnd = (out == "true")
except Exception:
    pass

inhibit_on = False
pid_file = "/tmp/twilight_inhibit.pid"
if os.path.exists(pid_file):
    try:
        ipid = int(open(pid_file).read().strip())
        os.kill(ipid, 0)
        inhibit_on = b"systemd-inhibit" in open(f"/proc/{ipid}/cmdline", "rb").read()
    except Exception:
        inhibit_on = False

print(json.dumps({
    "temp": temp,
    "media": mstatus,
    "bat": bat,
    "bat_status": bat_status,
    "dnd": dnd,
    "inhibit_on": inhibit_on,
}))
