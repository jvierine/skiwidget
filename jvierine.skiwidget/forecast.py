"""Read point weather and regional avalanche forecasts, using Norwegian civil time throughout."""
import json
import fcntl
import os
from email.utils import parsedate_to_datetime
from pathlib import Path
from tempfile import NamedTemporaryFile
import re
from datetime import datetime, timedelta, time
from urllib.request import Request, build_opener, HTTPRedirectHandler
from zoneinfo import ZoneInfo

OSLO = ZoneInfo("Europe/Oslo")
MET = "https://api.met.no/weatherapi/locationforecast/2.0/compact"
NVE = "https://api01.nve.no/hydrology/forecast/avalanche/v6.3.2/api/AvalancheWarningByCoordinates/Detail/"
UA = "Skiwidget/1.0 (https://github.com/jvierine/skiwidget)"


class Direct(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def fetch(url):
    # Share unexpired responses across displays and shell reloads.
    folder = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "skiwidget"
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    path = folder / ("met.json" if url.startswith(MET + "?") else "nve.json")
    with (folder / "lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        now = datetime.now(OSLO).timestamp()
        try:
            if path.stat().st_size < 550000:
                saved = json.loads(path.read_bytes())
                if saved["url"] == url and now < saved["until"] <= now + 3600:
                    return saved["body"]
        except (OSError, ValueError, TypeError, KeyError):
            pass
        data, until = download(url, now)
        with NamedTemporaryFile(dir=folder, mode="w", delete=False) as tmp:
            json.dump(dict(url=url, until=until, body=data), tmp, ensure_ascii=False)
        os.replace(tmp.name, path)
        return data


def download(url, now):
    request = Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with build_opener(Direct).open(request, timeout=7) as response:
        body = response.read(512001)
        if len(body) > 512000:
            raise ValueError("Oversized response")
        until = now + 60
        if url.startswith(MET + "?") and response.headers.get("Expires"):
            until = min(now + 3600, parsedate_to_datetime(response.headers["Expires"]).timestamp())
        return json.loads(body), until


DIRECTIONS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]


def terrain(row):
    problems, winds = [], []
    for problem in (row.get("AvalancheProblems") or [])[:6]:
        if not isinstance(problem, dict):
            continue
        name = problem.get("AvalancheProblemTypeName")
        mask = problem.get("ValidExpositions")
        fill = problem.get("ExposedHeightFill")
        a, b = (problem.get("ExposedHeight" + n) for n in ("1", "2"))
        if not isinstance(mask, str) or not re.fullmatch("[01]{8}", mask):
            mask = ""
        if type(a) is not int or not 0 <= a <= 3000 or fill not in (1, 2, 3, 4):
            fill = 0
        if fill in (3, 4) and (type(b) is not int or not 0 <= b < a):
            fill = 0
        problems.append(dict(name=name[:120] if isinstance(name, str) else "",
                             mask=mask, band=fill, top=a if fill else 0,
                             bottom=b if fill in (3, 4) else 0))
    mountain = row.get("MountainWeather") or {}
    for group in (mountain.get("MeasurementTypes") or [])[:20]:
        if group.get("Id") not in (20, 30):
            continue
        for item in (group.get("MeasurementSubTypes") or [])[:12]:
            if item.get("Id") != 50 or not isinstance(item.get("Value"), str):
                continue
            compass = item["Value"].replace("Ø", "E").replace("V", "W")
            if compass in DIRECTIONS and compass not in winds:
                winds.append(compass)
    return dict(problems=problems, winds=winds)


DEFAULT = {"name": "Tromsø", "lat": 69.6492, "lon": 18.9553}


def location(value):
    if not isinstance(value, dict):
        raise ValueError("Expected a location object")
    name = value.get("name")
    if not isinstance(name, str) or not name.strip() or len(name) > 60 or not name.isprintable():
        raise ValueError("Invalid location name")
    coords = []
    for key, limit in (("lat", 90), ("lon", 180)):
        n = value.get(key)
        if type(n) not in (int, float) or not -limit <= n <= limit:
            raise ValueError("Invalid " + key)
        coords.append(f"{n:.4f}")
    return name.strip(), *coords


def region_for(rows):
    if not isinstance(rows, list) or not 1 <= len(rows) <= 14:
        raise ValueError("No unique avalanche region")
    regions = {(r["RegionId"], r["RegionName"]) for r in rows}
    if len(regions) != 1:
        raise ValueError("Mixed regions")
    rid, name = regions.pop()
    if (type(rid) is not int or rid <= 0 or not isinstance(name, str)
            or not re.fullmatch(r"[\w .’'()-]{1,80}", name) or not name[0].isalpha()):
        raise ValueError("Invalid region")
    return rid, name


def warning(rows, day, region):
    if not isinstance(rows, list) or len(rows) != 1:
        return {}
    row = rows[0]
    if ((row["RegionId"], row["RegionName"]) != region
            or row["ValidFrom"] != day + "T00:00:00"
            or row["ValidTo"] != day + "T23:59:59"
            or str(row["DangerLevel"]) not in ("1", "2", "3", "4", "5")):
        return {}
    def clean(key):
        value = row.get(key)
        if not isinstance(value, str) or len(value) > 8000:
            return ""
        return "\n".join(line.strip() for line in value.splitlines()).strip()

    paragraphs = [clean("MainText"), clean("AvalancheDanger")]
    try:
        extra = terrain(row)
    except (AttributeError, ValueError, TypeError):
        extra = {}
    return dict(**extra, level=int(row["DangerLevel"]), trend=row.get("IsTendency") is True,
                summary="\n\n".join(dict.fromkeys(filter(None, paragraphs))))


def number(value, low, high):
    if type(value) not in (float, int) or not low <= value <= high:
        raise ValueError("Out of range")
    return round(value, 1)


def weather(data, now, days):
    groups = {day: [] for day in days}
    current = {}
    for entry in data["properties"]["timeseries"][:200]:
        stamp = datetime.fromisoformat(entry["time"]).astimezone(OSLO)
        day = stamp.date().isoformat()
        if day not in groups or stamp.timestamp() <= now.timestamp() - 3600:
            continue
        values = entry["data"]
        details = values["instant"]["details"]
        period = values.get("next_1_hours") or values.get("next_6_hours")
        if not period:
            continue
        code = period["summary"]["symbol_code"]
        if not re.fullmatch("[a-z_]{1,64}", code):
            raise ValueError("Invalid symbol")
        point = dict(hour=stamp.hour, code=code,
                     temp=number(details["air_temperature"], -90, 60),
                     direction=number(details["wind_from_direction"], 0, 360),
                     wind=number(details["wind_speed"], 0, 120))
        groups[day].append(point)
        if stamp.timestamp() <= now.timestamp():
            current = point
    daily = {}
    for day, points in groups.items():
        if not points:
            continue
        strongest = max(points, key=lambda x: x["wind"])
        temps = [p["temp"] for p in points]
        daily[day] = dict(low=min(temps), high=max(temps), wind=strongest["wind"],
                          direction=strongest["direction"],
                          code=min(points, key=lambda x: abs(x["hour"] - 12))["code"])
    return current, daily


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("language", nargs="?", choices=["en", "no"], default="en")
    parser.add_argument("--location", default=json.dumps(DEFAULT), help="JSON with name, lat and lon")
    args = parser.parse_args()
    try:
        name, lat, lon = location(json.loads(args.location))
    except ValueError:
        print(json.dumps({"invalidLocation": True}))
        return
    now = datetime.now(OSLO)
    days = [(now.date() + timedelta(days=n)).isoformat() for n in range(7)]
    midnight = datetime.combine(now.date() + timedelta(days=1), time(), OSLO)
    out = dict(name=name, point=f"{lat},{lon}", checked=now.strftime("%H:%M"), expires=int(midnight.timestamp()) * 1000,
               fetched=int(now.timestamp()) * 1000, days=[dict(date=d) for d in days])
    lang = 1 if args.language == "no" else 2
    try:
        rows = fetch(f"{NVE}{lat}/{lon}/{lang}/{days[0]}/{days[-1]}")
        region = region_for(rows)
        out["region"] = region[1]
        for item in out["days"]:
            day = item["date"]
            matches = [r for r in rows if r.get("ValidFrom") == day + "T00:00:00"]
            item.update(warning(matches, day, region))
            item["unrated"] = len(matches) == 1 and str(matches[0].get("DangerLevel")) == "0"
    except Exception as exc:
        print("Varsom", type(exc).__name__, file=sys.stderr)
    try:
        out["current"], daily = weather(fetch(f"{MET}?lat={lat}&lon={lon}"), now, days)
        for item in out["days"]:
            item.update(daily.get(item["date"], {}))
    except Exception as exc:
        print("Yr", type(exc).__name__, file=sys.stderr)
    print(json.dumps(out))


if __name__ == "__main__":
    main()
