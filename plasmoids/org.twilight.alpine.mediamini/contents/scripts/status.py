#!/usr/bin/env python3
import glob, json, os, subprocess, sys, time, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from weather_config import load_coordinates

cache_file = "/tmp/nexus_weather_full_cache.json"
wdata = {"temp": "24°C", "feels": "24°C", "humidity": 48, "wind": 9, "cond": "Clear Sky", "daily": []}
wmo_map = {
    0: "Clear Sky", 1: "Mainly Clear", 2: "Partly Cloudy", 3: "Overcast",
    45: "Foggy", 48: "Rime Fog", 51: "Light Drizzle", 61: "Light Rain",
    63: "Moderate Rain", 65: "Heavy Rain", 80: "Rain Showers", 95: "Thunderstorm"
}
need_fetch = True
if os.path.exists(cache_file):
    try:
        with open(cache_file) as f:
            c = json.load(f)
        wdata = c.get("data", wdata)
        if time.time() - c.get("ts", 0) < 900:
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
        d = json.loads(urllib.request.urlopen(url, timeout=3).read().decode())
        cur = d.get("current", {})
        daily = d.get("daily", {})
        days = []
        for i in range(min(5, len(daily.get("time", [])))):
            days.append({"date": daily["time"][i][5:], "hi": int(round(daily["temperature_2m_max"][i])), "lo": int(round(daily["temperature_2m_min"][i])), "cond": wmo_map.get(daily["weather_code"][i], "Clear")})
        wdata = {
            "temp": f"{int(round(cur.get('temperature_2m', 24)))}°C",
            "feels": f"{int(round(cur.get('apparent_temperature', 24)))}°C",
            "humidity": int(round(cur.get("relative_humidity_2m", 50))),
            "wind": int(round(cur.get("wind_speed_10m", 8))),
            "cond": wmo_map.get(cur.get("weather_code", 0), "Clear"),
            "daily": days
        }
        with open(cache_file, "w") as f:
            json.dump({"data": wdata, "ts": time.time()}, f)
    except Exception:
        pass

def cmd_out(args, timeout=0.5):
    try:
        return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=timeout).strip()
    except Exception:
        return ""

mstatus = cmd_out(["playerctl", "status"], 0.4) or "Stopped"

wifi_on = (cmd_out(["nmcli", "radio", "wifi"], 0.5) == "enabled")
wifi_ssid = "Disconnected"
if wifi_on:
    for line in cmd_out(["nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "dev", "status"], 0.5).splitlines():
        parts = line.split(":", 2)
        if len(parts) == 3 and parts[0] == "wifi" and parts[1] == "connected":
            wifi_ssid = parts[2] or "Connected"
            break

bt_on = "Powered: yes" in cmd_out(["bluetoothctl", "show"], 0.5)

vol_pct = 50
muted = False
vout = cmd_out(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], 0.4)
if vout:
    muted = "MUTED" in vout
    parts = vout.split()
    if len(parts) >= 2:
        try:
            vol_pct = int(round(float(parts[1]) * 100))
        except Exception:
            pass

mic_pct = 100
mic_muted = False
mout = cmd_out(["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"], 0.4)
if mout:
    mic_muted = "MUTED" in mout
    parts = mout.split()
    if len(parts) >= 2:
        try:
            mic_pct = int(round(float(parts[1]) * 100))
        except Exception:
            pass

bright_pct = 80
bright_max = 100
bc = cmd_out(["qdbus6", "org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement/Actions/BrightnessControl", "brightness"], 0.4)
bm = cmd_out(["qdbus6", "org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement/Actions/BrightnessControl", "brightnessMax"], 0.4)
if bc.isdigit() and bm.isdigit():
    bright_max = max(1, int(bm))
    bright_pct = int(round(100.0 * int(bc) / bright_max))

night_on = (cmd_out(["qdbus6", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.freedesktop.DBus.Properties.Get", "org.kde.KWin.NightLight", "running"], 0.4) == "true")
night_inhibited = (cmd_out(["qdbus6", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.freedesktop.DBus.Properties.Get", "org.kde.KWin.NightLight", "inhibited"], 0.4) == "true")
night_temp = 6500
night_target = 4500
nt_raw = cmd_out(["qdbus6", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.freedesktop.DBus.Properties.Get", "org.kde.KWin.NightLight", "currentTemperature"], 0.4)
if nt_raw.isdigit():
    night_temp = int(nt_raw)
ntg_raw = cmd_out(["qdbus6", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.freedesktop.DBus.Properties.Get", "org.kde.KWin.NightLight", "targetTemperature"], 0.4)
if ntg_raw.isdigit():
    night_target = int(ntg_raw)
dnd = (cmd_out(["qdbus6", "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.DBus.Properties.Get", "org.freedesktop.Notifications", "Inhibited"], 0.4) == "true")
power_profile = cmd_out(["powerprofilesctl", "get"], 0.4) or "balanced"

def read_int(path):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except Exception:
        return None

bat = 100
bat_status = "Full"
bat_watts = 0.0
bat_time = ""
bat_health = -1
bat_cycles = -1
for bp in sorted(glob.glob("/sys/class/power_supply/BAT*")):
    try:
        with open(os.path.join(bp, "capacity")) as f:
            bat = int(f.read().strip())
        with open(os.path.join(bp, "status")) as f:
            bat_status = f.read().strip()
        p_now = read_int(os.path.join(bp, "power_now"))
        e_now = read_int(os.path.join(bp, "energy_now"))
        e_full = read_int(os.path.join(bp, "energy_full"))
        e_design = read_int(os.path.join(bp, "energy_full_design"))
        cycles = read_int(os.path.join(bp, "cycle_count"))
        if cycles is not None and cycles >= 0:
            bat_cycles = cycles
        if e_full and e_design and e_design > 0:
            bat_health = int(round(100.0 * e_full / e_design))
        if p_now and p_now > 0:
            bat_watts = round(p_now / 1_000_000.0, 1)
            hrs = None
            if bat_status == "Discharging" and e_now is not None:
                hrs = e_now / p_now
            elif bat_status == "Charging" and e_now is not None and e_full is not None and e_full > e_now:
                hrs = (e_full - e_now) / p_now
            if hrs is not None and 0 < hrs < 99:
                mins = int(round(hrs * 60))
                h, m = divmod(mins, 60)
                bat_time = f"{h}h {m}m" if h > 0 else f"{m}m"
        break
    except Exception:
        pass

# Paired KDE Connect devices
devices = []
dev_ids_raw = cmd_out(["qdbus6", "org.kde.kdeconnect", "/modules/kdeconnect", "org.kde.kdeconnect.daemon.devices", "false", "true"], 0.5)
for did in dev_ids_raw.splitlines():
    did = did.strip()
    if not did:
        continue
    name = cmd_out(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{did}", "org.freedesktop.DBus.Properties.Get", "org.kde.kdeconnect.device", "name"], 0.3) or did
    reachable = cmd_out(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{did}", "org.freedesktop.DBus.Properties.Get", "org.kde.kdeconnect.device", "isReachable"], 0.3) == "true"
    phone_bat = -1
    if reachable:
        pb = cmd_out(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{did}/battery", "org.freedesktop.DBus.Properties.Get", "org.kde.kdeconnect.device.battery", "charge"], 0.3)
        if pb.lstrip("-").isdigit():
            phone_bat = int(pb)
    devices.append({"id": did, "name": name, "reachable": reachable, "battery": phone_bat})

# Manual sleep/screen-lock inhibition state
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
    "weather": wdata,
    "media": mstatus,
    "wifi_on": wifi_on,
    "wifi_ssid": wifi_ssid,
    "bt_on": bt_on,
    "vol": vol_pct,
    "muted": muted,
    "mic": mic_pct,
    "mic_muted": mic_muted,
    "bright": bright_pct,
    "bright_max": bright_max,
    "night_on": night_on,
    "night_inhibited": night_inhibited,
    "night_temp": night_temp,
    "night_target": night_target,
    "dnd": dnd,
    "inhibit_on": inhibit_on,
    "power_profile": power_profile,
    "bat": bat,
    "bat_status": bat_status,
    "bat_watts": bat_watts,
    "bat_time": bat_time,
    "bat_health": bat_health,
    "bat_cycles": bat_cycles,
    "devices": devices,
}))
