#!/usr/bin/env python3
# Current temperature for Waybar, from open-meteo.com (no key needed).
# Place: ~/.config/senda/settings. Words: ~/.local/share/senda/languages
import html, json, os, shlex, sys, time, urllib.request

def read(path):
    """Read a file of NAME="value" lines. A missing file is the same as an empty one."""
    try:
        with open(os.path.expanduser(path)) as f:
            return dict(w.split("=", 1) for w in shlex.split(f.read(), comments=True) if "=" in w)
    except (OSError, ValueError):
        return {}

settings = read("~/.config/senda/settings")
PLACE, LAT, LON = (settings.get("WEATHER_" + n, "") for n in ("PLACE", "LATITUDE", "LONGITUDE"))
if not (PLACE and LAT and LON):
    sys.exit()                           # no place set: hide the weather

# English first, then the language (fr), then its regional version (fr_CA) if there is one
env = os.environ
lang = settings.get("BAR_LANGUAGE") or env.get("LC_ALL") or env.get("LC_MESSAGES") or env.get("LANG", "")
lang = lang.split(".")[0].split("@")[0]
words = {}
for name in ("en", lang.split("_")[0], lang):
    words |= read("~/.local/share/senda/languages/" + name)

def T(name):
    return words.get("WEATHER_" + name, name.replace("_", " ").capitalize())

CACHE = os.path.expanduser("~/.cache/waybar-weather-" + LAT + "," + LON + ".json")
URL = (f"https://api.open-meteo.com/v1/forecast?latitude={LAT}&longitude={LON}"
       "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day"
       "&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max"
       "&timezone=auto&forecast_days=1")

def sky(code, day):
    """WMO weather code -> (icon, description)"""
    if code <= 1:  return ("\U000f0599" if day else "\U000f0594"), T("CLEAR")
    if code == 2:  return ("\U000f0595" if day else "\U000f0f31"), T("PARTLY_CLOUDY")
    if code == 3:  return "\U000f0590", T("CLOUDY")
    if code <= 48: return "\U000f0591", T("FOG")
    if code <= 57: return "\U000f0597", T("DRIZZLE")
    if code in (71, 73, 75, 77, 85, 86): return "\U000f0598", T("SNOW")
    if code >= 95: return "\U000f0593", T("STORM")
    return "\U000f0597", T("RAIN")

data = None
for attempt in range(6):                 # Wi-Fi may not be up yet right after login
    try:
        with urllib.request.urlopen(URL, timeout=8) as r:
            data = json.load(r)
        data["current"], data["daily"]
        break
    except (OSError, ValueError, KeyError):
        data = None
        time.sleep(10)
if data:
    try:
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "w") as f:
            json.dump(data, f)
    except OSError:
        pass
else:                                    # offline: last value if under 2 h old, else hide
    try:
        if time.time() - os.path.getmtime(CACHE) < 7200:
            with open(CACHE) as f:
                data = json.load(f)
    except (OSError, ValueError):
        pass

if data:
    c, d = data["current"], data["daily"]
    t = c["temperature_2m"]
    icon, text = sky(c["weather_code"], c["is_day"])
    tip = (f"{PLACE}: {text}\n{T('FEELS_LIKE')}: {c['apparent_temperature']:.0f}°C\n"
           f"{T('MIN_MAX')}: {d['temperature_2m_min'][0]:.0f}°C / {d['temperature_2m_max'][0]:.0f}°C\n"
           f"{T('RAIN_CHANCE')}: {d['precipitation_probability_max'][0]}%\n"
           f"{T('HUMIDITY')}: {c['relative_humidity_2m']}%\n{T('WIND')}: {c['wind_speed_10m']:.0f} km/h")
    level = "sunny" if c["weather_code"] <= 1 and c["is_day"] else "other"
    print(json.dumps({"text": f"{icon} {PLACE}: {t:.0f}°C", "tooltip": html.escape(tip), "class": level}))
