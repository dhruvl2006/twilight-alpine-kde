#!/usr/bin/env python3
"""Shared weather configuration loader for Twilight Alpine KDE."""
import json
import os


def weather_config_path() -> str:
    xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(xdg, "twilight-alpine", "weather.json")


def load_coordinates() -> tuple[float, float]:
    path = weather_config_path()
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        lat = float(data.get("latitude", 0.0))
        lon = float(data.get("longitude", 0.0))
        if -90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0:
            return lat, lon
    except Exception:
        pass
    return 0.0, 0.0
