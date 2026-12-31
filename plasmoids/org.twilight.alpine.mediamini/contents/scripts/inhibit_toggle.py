#!/usr/bin/env python3
"""Toggle manual sleep and screen-lock inhibition via systemd-inhibit."""
import os, signal, subprocess, sys, time

PID_FILE = "/tmp/twilight_inhibit.pid"

def is_active():
    if not os.path.exists(PID_FILE):
        return False
    try:
        pid = int(open(PID_FILE).read().strip())
        os.kill(pid, 0)
        cmd = open(f"/proc/{pid}/cmdline", "rb").read()
        return b"systemd-inhibit" in cmd or b"sleep" in cmd
    except Exception:
        try:
            os.remove(PID_FILE)
        except Exception:
            pass
        return False

def turn_off():
    if os.path.exists(PID_FILE):
        try:
            pid = int(open(PID_FILE).read().strip())
            try:
                os.killpg(os.getpgid(pid), signal.SIGTERM)
            except Exception:
                os.kill(pid, signal.SIGTERM)
        except Exception:
            pass
        try:
            os.remove(PID_FILE)
        except Exception:
            pass
    # Clean up any stray Twilight Top Bar inhibit process
    subprocess.run(
        ["pkill", "-f", "[s]ystemd-inhibit.*Twilight Top Bar"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

def turn_on():
    if is_active():
        return
    proc = subprocess.Popen(
        [
            "systemd-inhibit",
            "--what=idle:sleep",
            "--who=Twilight Top Bar",
            "--why=Manually blocked sleep and screen locking",
            "sleep",
            "infinity",
        ],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    with open(PID_FILE, "w") as f:
        f.write(str(proc.pid))
    time.sleep(0.15)

mode = sys.argv[1] if len(sys.argv) > 1 else "status"
if mode == "on":
    turn_on()
elif mode == "off":
    turn_off()
elif mode == "toggle":
    if is_active():
        turn_off()
    else:
        turn_on()

print("true" if is_active() else "false")
