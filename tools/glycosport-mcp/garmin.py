"""Your own Garmin Connect data through the Garmin Connect Personal API (no dependencies).

    python3 garmin.py              activities of the last 30 days, into the FIT folder
    python3 garmin.py 90           the last 90 days
    python3 garmin.py fitxer.zip   only show what the MCP reads from a file you already have

server.py uses download() and daily(). The key is read from GARMIN_PERSONAL_API_KEY or
~/.config/garmin/connect-personal-api-key, the same places as Garmin's own client
(github.com/garmin/connect-personal-api-python), and is sent only to Garmin.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import date, timedelta
from pathlib import Path

import fit

BASE = "https://personal.connectapi.garmin.com"
KEY_FILE = Path("~/.config/garmin/connect-personal-api-key").expanduser()
_token = [None, 0.0]


def api_key():
    key = os.environ.get("GARMIN_PERSONAL_API_KEY") or (KEY_FILE.read_text() if KEY_FILE.is_file() else "")
    if not key.strip():
        raise RuntimeError(f"Falta la clau personal de Garmin: desa-la a {KEY_FILE} o a GARMIN_PERSONAL_API_KEY")
    return key.strip()


def request(path, authorization, method="GET", accept="application/json"):
    call = urllib.request.Request(BASE + path, method=method, headers={"Authorization": authorization, "Accept": accept})
    with urllib.request.urlopen(call, timeout=60) as response:
        return response.read()


def token():
    """The bearer token, asked for again after 12 h (Garmin's last 24 h)."""
    if time.time() - _token[1] > 12 * 3600:
        _token[:] = ["Bearer " + request("/personalapitoken-service/personal-api/personal-api-key/token",
                                         "ApiKey " + api_key(), "POST", "*/*").decode().strip(), time.time()]
    return _token[0]


def get(path):
    return json.loads(request(path, token()) or b"null")


def folder():
    """Where server.py looks for FIT files."""
    export = Path(os.environ.get("GLYCOSPORT_EXPORT", "~/Downloads")).expanduser()
    return Path(os.environ.get("GLYCOSPORT_FIT", str(export if export.is_dir() else export.parent))).expanduser()


def describe(data):
    """One line per activity in the file: what fit.py (and so the MCP) gets out of it."""
    lines = []
    for payload in fit.fit_files(data):
        try:
            activity = fit.read(payload)
        except fit.FitError as error:
            lines.append(f"no llegible: {error}")
            continue
        fields = sorted({name for row in activity["records"] for name in row} - {"t"})
        lines.append(f"{activity['start']:%Y-%m-%d %H:%M} UTC · {len(activity['records'])} registres ({', '.join(fields)})"
                     f" · {len(activity['rr'])} intervals R-R · resum: {', '.join(sorted(activity['summary']))}")
    return lines or ["sense fitxer FIT"]


def download(days):
    since = date.today() - timedelta(days=days)
    # shortcut: one page of 99 activities per run, add paging with start= if a run needs more
    found = get(f"/activitylist-service/activities/search/activities?startDate={since}&limit=99") or []
    target = folder()
    for activity in found:
        path = target / f"garmin-{int(activity['activityId'])}.zip"
        if not path.exists():  # files already here are not asked for again
            try:
                path.write_bytes(request(f"/download-service/files/activity/{int(activity['activityId'])}", token(),
                                         accept="application/zip, application/x-zip-compressed, application/octet-stream"))
            except urllib.error.HTTPError as error:
                print(f"{path.name}\n  no baixat: {error}")
                continue
        print(path.name, *describe(path.read_bytes()), sep="\n  ")
    print(f"{len(found)} activitats des del {since} a {target}")


def daily(since, until):
    """Per day: sleep, overnight HRV, resting heart rate, stress and Body Battery. At most 31 days (Garmin's sleep limit)."""
    days = {}
    for row in (get(f"/usersummary-service/v2/dailysummaries?startDate={since}&endDate={until}") or {}).get("data", []):
        heart, stress, battery = (row.get(name) or {} for name in ("heartRate", "stress", "bodyBattery"))
        days[row["calendarDate"]] = {"fc_repos": heart.get("restingValue"), "estres_mitja": stress.get("avgLevel"),
                                     "body_battery_min": battery.get("minValue"), "body_battery_max": battery.get("maxValue")}
    for row in get(f"/sleep-service/sleep/dailySleepSummariesByDate?startDate={since}&endDate={until}") or []:
        if not row.get("calendarDate"):   # a night without sleep data comes back as a row with no date
            continue
        hours = lambda name: round(row[name] / 3600, 1) if row.get(name) else None
        awake = row.get("awakeSleepSeconds")
        days.setdefault(row["calendarDate"], {}).update(
            son_hores=hours("sleepTimeSeconds"), son_profund_h=hours("deepSleepSeconds"), son_rem_h=hours("remSleepSeconds"),
            despert_min=round(awake / 60) if awake is not None else None,
            son_puntuacio=((row.get("sleepScores") or {}).get("overall") or {}).get("value"))
    for row in (get(f"/hrv-service/hrv/daily/{since}/{until}") or {}).get("hrvSummaries", []):
        days.setdefault(row["calendarDate"], {}).update(hrv_nit_ms=row.get("lastNightAvg"), hrv_estat=row.get("status"))
    return [dict(dia=day, **values) for day, values in sorted(days.items())]


def vo2max(since, until):
    """Garmin's VO2 max estimates, one row per day it was updated (a year fits in one call)."""
    rows = []
    for row in get(f"/metrics-service/metrics/maxmet/daily/{since}/{until}") or []:
        generic, cycling = row.get("generic") or {}, row.get("cycling") or {}
        day = generic.get("calendarDate") or cycling.get("calendarDate")
        if day:
            rows.append({"dia": day, "vo2max": generic.get("vo2MaxPreciseValue") or generic.get("vo2MaxValue"),
                         "vo2max_ciclisme": cycling.get("vo2MaxPreciseValue") or cycling.get("vo2MaxValue")})
    return sorted(rows, key=lambda r: r["dia"])


if __name__ == "__main__":
    argument = sys.argv[1] if len(sys.argv) > 1 else "30"
    try:
        if argument.isdigit():
            download(int(argument))
        else:
            print(*describe(Path(argument).expanduser().read_bytes()), sep="\n")
    except RuntimeError as error:
        sys.exit(str(error))
    except urllib.error.URLError as error:  # 401: wrong or expired key; 429: too many requests
        sys.exit(f"Garmin: {error}")
