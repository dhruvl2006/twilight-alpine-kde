#!/usr/bin/env python3
import json, os, shutil

prev_file = "/tmp/nexus_cpu_prev"
with open("/proc/stat") as f:
    p = list(map(int, f.readline().split()[1:]))
idle = p[3] + (p[4] if len(p) > 4 else 0)
total = sum(p)
cpu_pct = 0
if os.path.exists(prev_file):
    try:
        with open(prev_file) as f:
            pi, pt = map(int, f.read().split())
        dt = max(1, total - pt)
        cpu_pct = max(0, min(100, int(round(100.0 * (1.0 - (idle - pi) / dt)))))
    except Exception:
        pass
try:
    with open(prev_file, "w") as f:
        f.write(f"{idle} {total}")
except Exception:
    pass

mem = {}
with open("/proc/meminfo") as f:
    for l in f:
        k, v = l.split(":", 1)
        mem[k] = int(v.strip().split()[0])
tot_gb = mem.get("MemTotal", 1) / (1024 * 1024)
used_gb = max(0.0, tot_gb - mem.get("MemAvailable", 0) / (1024 * 1024))
ram_pct = int(round(100.0 * used_gb / max(0.1, tot_gb)))

du = shutil.disk_usage("/")
ssd_pct = int(round(100.0 * du.used / max(1, du.total)))
ssd_used_gb = int(round(du.used / (1024**3)))
ssd_tot_gb = int(round(du.total / (1024**3)))

print(json.dumps({
    "cpu": cpu_pct,
    "ram": ram_pct, "ram_detail": f"{used_gb:.1f}/{tot_gb:.0f}G",
    "ssd": ssd_pct, "ssd_detail": f"{ssd_used_gb}/{ssd_tot_gb}G",
}))
