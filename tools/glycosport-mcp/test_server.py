"""Smallest check that fails if the analysis breaks: python3 test_server.py"""
import json, os, struct, tempfile
from datetime import date, datetime, timezone
from pathlib import Path

EPOCH = datetime(1989, 12, 31, tzinfo=timezone.utc)


def fit_bytes(start, minutes, hr, temp, speed, power, rr):
    """A tiny but valid FIT activity: session, a record every 10 s, R-R intervals."""
    ts = int((start - EPOCH).total_seconds())
    body = bytearray()
    body += bytes([0x40, 0, 0]) + struct.pack("<HB", 18, 3) + bytes([2, 4, 0x86, 5, 1, 0x00, 7, 4, 0x86])
    body += bytes([0x00]) + struct.pack("<IBI", ts, 1, minutes * 60 * 1000)
    body += bytes([0x41, 0, 0]) + struct.pack("<HB", 20, 5) + bytes([253, 4, 0x86, 3, 1, 0x02, 13, 1, 0x01, 73, 4, 0x86, 7, 2, 0x84])
    for k in range(0, minutes * 60 + 1, 10):
        late = k > minutes * 30  # second half: same pace, higher heart rate (drift)
        body += bytes([0x01]) + struct.pack("<IBbIH", ts + k, hr + (10 if late else 0), temp, int(speed * 1000), power)
    body += bytes([0x42, 0, 0]) + struct.pack("<HB", 78, 1) + bytes([0, 10, 0x84])
    for k in range(0, len(rr), 5):
        chunk = (rr[k:k + 5] + [0xFFFF] * 5)[:5]
        body += bytes([0x02]) + struct.pack("<5H", *chunk)
    header = struct.pack("<BBHI4sH", 14, 0x10, 2132, len(body), b".FIT", 0)
    return header + bytes(body) + b"\x00\x00"


folder = Path(tempfile.mkdtemp())
export = {
    "version": 5,
    "sessions": [{"name": "Tirada", "startedAt": "2026-10-01T08:00:00Z", "endedAt": "2026-10-01T09:00:00Z", "durationMinutes": 60}],
    "activitySamples": [{"timestamp": "2026-10-01T09:00:00Z", "startTimestamp": "2026-10-01T08:00:00Z",
                         "sport": 1, "heartRate": 150, "distance": 10000, "totalAscent": 120, "elapsedMilliseconds": 3600000}],
    "glucoseSamples": [{"timestamp": f"2026-10-01T{8 + m // 60:02d}:{m % 60:02d}:00Z", "glucose": g}
                       for m, g in [(-3, 160), (15, 140), (30, 110), (40, 68), (45, 64), (50, 80), (60, 100), (90, 130)]],
    "interventions": [{"kind": "carbohydrates", "amount": 20, "timestamp": "2026-10-01T08:40:00Z",
                       "sessionStart": "2026-10-01T08:00:00Z", "source": "garmin"}],
}
(folder / "glycosport-sessions.json").write_text(json.dumps(export))
rr = [600 + (k % 3) * 10 for k in range(400)]
(folder / "tirada.fit").write_bytes(fit_bytes(datetime(2026, 10, 1, 8, 1, tzinfo=timezone.utc), 60, 140, 18, 3.0, 200, rr))
(folder / "altra.fit").write_bytes(fit_bytes(datetime(2026, 9, 28, 18, 0, tzinfo=timezone.utc), 30, 130, 22, 2.5, 180, rr))
os.environ.update(GLYCOSPORT_EXPORT=str(folder), GLYCOSPORT_FC_MAX="190", GLYCOSPORT_FC_REPOS="55")
import garmin
garmin.KEY_FILE = folder / "no-key"   # the tests never read a real key or call Garmin
os.environ.pop("GARMIN_PERSONAL_API_KEY", None)
import server

r = server.tool_response({"id": "2026-10-01T08:00:00Z"})
assert r["glucosa_inici"] == 160 and r["glucosa_final"] == 100, r
assert r["glucosa_minima"] == 64 and r["minuts_fins_al_minim"] == 45, r
assert r["esport"] == "córrer", r
assert r["hipoglucemies"] == [{"inici": "2026-10-01T08:40:00Z", "minuts": 10, "minim": 64}], r["hipoglucemies"]
assert r["anotacions"][0]["glucosa"] == 68 and r["anotacions"][0]["glucosa_15_min"] == 80 and r["anotacions"][0]["glucosa_30_min"] == 100
assert r["durant"]["per_sota_pct"] == 29, r["durant"]
e = r["esforç"]
assert e["fitxer_fit"] == "tirada.fit", e
assert e["fc_mitjana"] == 145 and e["fc_maxima"] == 150, e
assert e["temperatura_c"] == {"mitjana": 18.0, "minima": 18, "maxima": 18}, e
assert e["potencia_mitjana_w"] == 200 and e["desacoblament_pct"] > 0, e
assert e["minuts_per_zona"]["Z3"] + e["minuts_per_zona"]["Z4"] == 60 and e["trimp"] > 0, e
assert e["hrv_rmssd"]["batecs"] == 400 and e["hrv_rmssd"]["mitjana_ms"] > 0, e["hrv_rmssd"]

listed = server.tool_list({})["sessions"]
assert [s["font"] for s in listed] == ["Glycosport + FIT", "FIT"], listed
load = server.tool_load({"dies": 400})
assert load["dies"][0]["dia"] == "2026-09-28" and load["dies"][0]["carrega"] > 0, load["dies"][:2]
assert server.tool_patterns({})["sessions_analitzades"] == 1
assert server.handle({"method": "tools/call", "params": {"name": "resposta_glucosa", "arguments": {"id": "2001-01-01"}}})["isError"]
# A bad line gets an error and the server keeps going.
assert server.reply_to("not json")["error"]["code"] == -32700
assert server.reply_to("[1]")["error"]["code"] == -32600
assert server.reply_to('{"jsonrpc":"2.0","id":7,"method":"tools/list","params":[1]}')["id"] == 7
assert server.reply_to('{"jsonrpc":"2.0","id":8,"method":"ping"}')["result"] == {}

# The same activity downloaded twice (a .zip and its .fit) counts once.
import zipfile
with zipfile.ZipFile(folder / "tirada.zip", "w") as z:
    z.writestr("123_ACTIVITY.fit", (folder / "tirada.fit").read_bytes())
assert [s["font"] for s in server.tool_list({})["sessions"]] == ["Glycosport + FIT", "FIT"]
assert server.tool_load({"dies": 400}) == load

# An Android export (short keys, epoch seconds) reads the same.
start = int(datetime(2026, 10, 1, 8, 0, tzinfo=timezone.utc).timestamp())
android = {
    "version": 5,
    "sessions": [{"name": "Tirada", "startedAt": "2026-10-01T08:00:00Z", "endedAt": "2026-10-01T09:00:00Z", "durationMinutes": 60}],
    "activitySamples": [{"ts": start + 3600, "start": start, "sport": 1, "hr": 150, "dist": 10000, "asc": 120, "elapsed": 3600000}],
    "glucoseSamples": [{"ts": start + m * 60, "sg": g}
                       for m, g in [(-3, 160), (15, 140), (30, 110), (40, 68), (45, 64), (50, 80), (60, 100), (90, 130)]],
    "interventions": [{"id": "a", "kind": "carbohydrates", "amount": 20, "ts": start + 2400, "sessionStart": start, "source": "garmin"}],
}
android_file = folder / "glycosport-sessions-android.json"
android_file.write_text(json.dumps(android))
os.environ["GLYCOSPORT_EXPORT"] = str(android_file)
a = server.tool_response({"id": "2026-10-01T08:00:00Z"})
assert (a["glucosa_inici"], a["glucosa_minima"], a["glucosa_final"]) == (160, 64, 100), a
assert a["anotacions"][0]["glucosa"] == 68, a["anotacions"]
assert a["esport"] == "córrer" and a["esforç"]["fitxer_fit"] in ("tirada.fit", "tirada.zip"), a

# Garmin Personal API (stubbed): the server downloads new activities itself, the key only goes to
# the token call (once), and a file already there is not downloaded again.
calls = []
def fake_request(path, authorization, method="GET", accept="application/json"):
    calls.append((path.split("?")[0], authorization))
    if path.endswith("/token"):
        return b"jwt\n"
    if "search/activities" in path:
        return json.dumps([{"activityId": 123}]).encode()
    if "dailysummaries" in path:
        return json.dumps({"data": [{"calendarDate": "2026-10-01", "heartRate": {"restingValue": 48},
                                     "stress": {"avgLevel": 30}, "bodyBattery": {"minValue": 20, "maxValue": 90}}]}).encode()
    if "sleep-service" in path:
        return json.dumps([{"calendarDate": "2026-10-01", "sleepTimeSeconds": 27000, "sleepScores": {"overall": {"value": 80}}},
                           {"calendarDate": None}]).encode()   # what Garmin sends for a night with no sleep data
    if "hrv-service" in path:
        return json.dumps({"hrvSummaries": [{"calendarDate": "2026-10-02", "lastNightAvg": 55, "status": "BALANCED"}]}).encode()
    return (folder / "tirada.zip").read_bytes()
garmin.request = fake_request
api_folder = Path(tempfile.mkdtemp())
os.environ.update(GLYCOSPORT_FIT=str(api_folder), GARMIN_PERSONAL_API_KEY="k")
server._synced = 0
assert not list(api_folder.glob("*.zip"))
assert [s["font"] for s in server.tool_list({})["sessions"]] == ["Glycosport + FIT"] and (api_folder / "garmin-123.zip").exists()
garmin.download(30)
assert [c for c in calls if c[1] == "ApiKey k"] == [("/personalapitoken-service/personal-api/personal-api-key/token", "ApiKey k")]
assert server.tool_daily({"dies": 400})["dies"] == [
    {"dia": "2026-10-01", "fc_repos": 48, "estres_mitja": 30, "body_battery_min": 20, "body_battery_max": 90,
     "son_hores": 7.5, "son_puntuacio": 80},
    {"dia": "2026-10-02", "hrv_nit_ms": 55, "hrv_estat": "BALANCED"}]

# The night before goes with the session and into the patterns (one Garmin call covers the month).
assert "nit_abans_garmin" not in r   # asked before there was a key
server._days_failed = 0
garmin.date = type("Today", (date,), {"today": classmethod(lambda cls: cls(2026, 10, 20))})
server.date = garmin.date
before = len(calls)
night = server.tool_response({"id": "2026-10-01T08:00:00Z"})["nit_abans_garmin"]
assert night == {"son_hores": 7.5, "son_puntuacio": 80, "fc_repos": 48}, night
p = server.tool_patterns({})
assert p["per_son_nit_abans"] == {"≥7 h": {"sessions": 1, "amb_hipoglucemia": 1, "canvi_per_hora_mitja": -60}}, p["per_son_nit_abans"]
assert p["sessions"][0]["son_hores"] == 7.5 and "son_puntuacio" in p["correlacio_amb_canvi_per_hora"]
assert len(calls) - before == 3, calls[before:]   # daily summaries, sleep and HRV, once
assert sum(c == ("/download-service/files/activity/123", "Bearer jwt") for c in calls) == 1, calls
line = garmin.describe((api_folder / "garmin-123.zip").read_bytes())[0]
assert "361 registres" in line and "fc" in line and "400 intervals R-R" in line, line
with zipfile.ZipFile(api_folder / "gpx.zip", "w") as z:   # an activity uploaded as GPX has no FIT inside
    z.writestr("123.gpx", "<gpx/>")
assert garmin.describe((api_folder / "gpx.zip").read_bytes()) == ["sense fitxer FIT"]
print("ok")
