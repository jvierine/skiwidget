"""Fetch a fixed Tromsø extent from seNorge and Kartverket on demand."""

import json
import os
import struct
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.request import Request, build_opener

from urllib.request import HTTPRedirectHandler
from zoneinfo import ZoneInfo

OSLO = ZoneInfo("Europe/Oslo")
UA = "Skiwidget/1.3 (https://github.com/jvierine/skiwidget)"


class Direct(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


BASE = "https://wms.geonorge.no/skwms1/wms.topograatone"
SNOW = "https://kart.nve.no/enterprise/services/seNorgeGrid_png/ImageServer/WMSServer"
# Same UTM 33N view and pixel grid for every day. 102 × 68 km.
PARAMS = (
    "?SERVICE=WMS&VERSION=1.1.1&REQUEST=GetMap&STYLES=&SRS=EPSG:25833"
    "&FORMAT=image/png&BBOX=603000,7697000,705000,7765000&WIDTH=1224&HEIGHT=816"
)
LIMIT = 5 * 1024 * 1024


def map_date(offset, today):
    if not 0 <= offset <= 6:
        raise ValueError("Invalid history offset")
    return (today - timedelta(days=offset)).isoformat()


def download(url):
    request = Request(url, headers={"User-Agent": UA, "Accept": "image/png"})
    with build_opener(Direct).open(request, timeout=12) as response:
        data = response.read(LIMIT + 1)
    if (
        len(data) > LIMIT
        or not data.startswith(b"\x89PNG\r\n\x1a\n")
        or data[12:24] != b"IHDR" + struct.pack(">II", 1224, 816)
        or not data.endswith(b"IEND\xaeB`\x82")
    ):
        raise ValueError("Unexpected WMS image")
    return data


def cached(path, url, ttl):
    if not path.exists() or time.time() - path.stat().st_mtime >= ttl:
        data = download(url)
        with NamedTemporaryFile(dir=path.parent, delete=False) as f:
            f.write(data)
        os.replace(f.name, path)
    return path.as_uri()


def maps(offset, force=False, layer="sd"):
    if layer not in ("sd", "sdfsw"):
        raise ValueError("Unknown map layer")
    today = datetime.now(OSLO).date()
    day = map_date(offset, today)
    folder = (
        Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
        / "skiwidget"
        / "tromso"
    )
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    # seNorge assigns daily accumulation to the day it starts. WMS uses the end date.
    end = (today - timedelta(days=offset) + timedelta(days=1)).isoformat()
    stamp = end if layer == "sdfsw" else day
    for old in folder.glob(f"{layer}-????-??-??.png"):
        if old.name < layer + "-" + map_date(6, today) + ".png":
            old.unlink(missing_ok=True)
    url = SNOW + PARAMS + f"&LAYERS={layer}&TRANSPARENT=TRUE&unitType=cm&TIME={stamp}"
    with ThreadPoolExecutor(2) as pool:
        terrain = pool.submit(
            cached,
            folder / "terrain.png",
            BASE + PARAMS + "&LAYERS=topograatone",
            30 * 86400,
        )
        depth = cached(
            folder / f"{layer}-{day}.png",
            url,
            0 if force else (3600 if offset < 2 else 86400),
        )
        return dict(
            day=day, layer=layer, offset=offset, terrain=terrain.result(), depth=depth
        )


if __name__ == "__main__":
    try:
        print(
            json.dumps(
                maps(
                    int(sys.argv[1]),
                    "--refresh" in sys.argv,
                    sys.argv[2]
                    if len(sys.argv) > 2 and not sys.argv[2].startswith("--")
                    else "sd",
                )
            )
        )
    except (ValueError, OSError, IndexError):
        print("{}")
