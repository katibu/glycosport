"""Smallest check that fails if the analysis breaks: python3 test_server.py"""
import json, os, struct, tempfile
from datetime import date, datetime, timedelta, timezone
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
                                     "stress": {"avgLevel": 30}, "bodyBattery": {"minValue": 20, "maxValue": 90},
                                     "respiration": {"avgValue": 13}, "movement": {"steps": {"value": 5000}},
                                     "intensityMinutes": {"moderate": 10, "vigorous": 0}, "pulseOx": {}}]}).encode()
    if "sleep-service" in path:
        return json.dumps([{"calendarDate": "2026-10-01", "sleepTimeSeconds": 27000, "sleepScores": {"overall": {"value": 80}},
                            "deepSleepSeconds": 5400, "remSleepSeconds": 7200, "awakeSleepSeconds": 600},
                           {"calendarDate": None}]).encode()   # what Garmin sends for a night with no sleep data
    if "maxmet" in path:
        return json.dumps([{"generic": {"calendarDate": "2026-10-03", "vo2MaxPreciseValue": 35.1}, "cycling": None},
                           {"generic": {"calendarDate": "2026-08-19", "vo2MaxPreciseValue": 34.3}, "cycling": None}]).encode()
    if "heartRateZones" in path:
        return json.dumps([{"sport": "CYCLING", "maxHeartRateUsed": 170, "restingHeartRateUsed": 50},
                           {"sport": "DEFAULT", "maxHeartRateUsed": 176, "restingHeartRateUsed": 57}]).encode()
    if "hrv-service" in path:
        return json.dumps({"hrvSummaries": [{"calendarDate": "2026-10-02", "lastNightAvg": 55, "status": "BALANCED"}]}).encode()
    return (folder / "tirada.zip").read_bytes()
real_request = garmin.request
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
     "respiracio_mitjana": 13, "passos": 5000, "minuts_moderats": 10, "minuts_vigorosos": 0,
     "son_hores": 7.5, "son_profund_h": 1.5, "son_rem_h": 2.0, "despert_min": 10, "son_puntuacio": 80},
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

# What the public pages of other training MCPs offer and fits glucose: VO2 max, today against the
# person's own weeks, the load jump, the power curve, and every tool marked read-only.
v = server.tool_vo2max({})
assert [x["vo2max"] for x in v["valors"]] == [34.3, 35.1] and v["canvi"] == 0.8, v
days = [{"dia": f"2026-10-{d:02d}", "hrv_nit_ms": 40} for d in range(1, 9)] + [{"dia": "2026-10-20", "hrv_nit_ms": 30}]
assert server.baseline(days, "2026-10-20", "hrv_nit_ms") == {"avui": 30, "mitjana": 40.0, "minim": 40, "maxim": 40, "dies": 8, "diferencia_pct": -25}
assert server.baseline(days[-3:], "2026-10-20", "hrv_nit_ms") == {"avui": 30} and server.baseline(days, "2026-10-21", "hrv_nit_ms") is None
t = server.tool_today({})
assert t["dia"] == "2026-10-20" and "avis" in t and "tsb" in str(t["carrega"]), t
today = date(2026, 10, 20)
jump = server.load_jump({today: 70.0, today - timedelta(days=10): 40.0, today - timedelta(days=40): 999.0}, today)
assert jump == {"ultims_7_dies": 70, "mitjana_setmanal_4_setmanes_abans": 10, "ratio": 7.0}, jump
assert load["salt_de_carrega"]["ratio"] is None
c = server.tool_curve({})
assert c["corba"][0] == {"durada": "5 s", "potencia_w": 200, "sessio": "2026-10-01T08:00:00Z"} and c["corba"][-1]["durada"] == "60 min", c
gappy = [{"t": datetime(2026, 1, 1, tzinfo=timezone.utc) + timedelta(seconds=s), "potencia": w} for s, w in [(0, 300), (5, 300), (65, 100), (66, 100)]]
assert server.power_curve(gappy) == {5: 300.0, 30: 150.0, 60: 75.0}, server.power_curve(gappy)   # 15 s at 300 W, then 50 s stopped: 4500 J

# Glucose older than the sessions, Garmin failing, the key window and long histories.
os.environ["GLYCOSPORT_EXPORT"] = str(folder / "glycosport-sessions.json")
listed = server.tool_list({})
assert "avisos" not in listed, listed   # the export's glucose reaches past the last session
late = dict(export, sessions=export["sessions"] + [{"name": "Nova", "startedAt": "2026-10-10T08:00:00Z", "endedAt": "2026-10-10T09:00:00Z", "durationMinutes": 60}])
(folder / "glycosport-sessions.json").write_text(json.dumps(late))
assert "fins al 2026-10-01" in server.tool_list({})["avisos"][0]
new = server.tool_response({"id": "2026-10-10T08:00:00Z"})
assert "No hi ha glucosa" in new["avis"] and "exporta de nou" in new["avis"], new
assert server.tool_patterns({})["sessions_sense_glucosa"] == 1 and "avis" in server.tool_patterns({})

import io, contextlib, urllib.error
def limited(*a, **k):
    raise urllib.error.HTTPError("u", 429, "Too Many Requests", {}, io.BytesIO(b"{}"))
working, garmin.request = garmin.request, limited
server._days.clear(); server._days_failed = 0
assert "massa peticions" in server.tool_response({"id": "2026-10-01T08:00:00Z"})["avis_garmin"]
garmin.request = working
server._days_failed = 0
assert "avis_garmin" not in server.tool_response({"id": "2026-10-01T08:00:00Z"})

# request() waits as long as Garmin says after a 429 and asks again.
answers = [urllib.error.HTTPError("u", 429, "Too Many Requests", {}, io.BytesIO(b'{"retryInSeconds":7}')), io.BytesIO(b"fine")]
naps = []
def fake_open(call, timeout):
    answer = answers.pop(0)
    if isinstance(answer, Exception):
        raise answer
    return contextlib.closing(answer)
garmin.urllib.request.urlopen, garmin.time.sleep = fake_open, naps.append
assert real_request("/x", "Bearer t") == b"fine" and naps == [7.0], naps

# The key is saved only once Garmin accepts it, readable by the user alone.
garmin.KEY_FILE = folder / "config" / "key"
def refuse(*a, **k):
    raise urllib.error.HTTPError("u", 401, "Unauthorized", {}, io.BytesIO(b""))
garmin.request = refuse
for bad in ("  ", "wrong"):
    try:
        garmin.save_key(bad); raise AssertionError("saved a bad key")
    except RuntimeError:
        assert not garmin.KEY_FILE.exists()
garmin.request = working
with contextlib.redirect_stdout(io.StringIO()):
    garmin.save_key(" abc\n")
assert garmin.KEY_FILE.read_text() == "abc" and garmin.KEY_FILE.stat().st_mode & 0o777 == 0o600

# A history longer than one page of 99 activities is read to the end.
pages = []
def paged(path, authorization, method="GET", accept="application/json"):
    if "search/activities" in path:
        start = int(path.split("start=")[1]); pages.append(start)
        return json.dumps([{"activityId": 1000 + start + k} for k in range(99 if start == 0 else 1)]).encode()
    return working(path, authorization, method, accept)
garmin.request = paged
os.environ["GLYCOSPORT_FIT"] = tempfile.mkdtemp()
with contextlib.redirect_stdout(io.StringIO()) as printed:
    garmin.download(400)
assert pages == [0, 99] and "100 activitats" in printed.getvalue() and len(list(Path(os.environ["GLYCOSPORT_FIT"]).glob("*.zip"))) == 100
garmin.request = working

# Every export in the folder is added up: an older one keeps what a newer one has dropped.
both = Path(tempfile.mkdtemp())
older = dict(export, interventions=[])
newer = {"version": 5,
         "sessions": [dict(export["sessions"][0], name="Tirada (corregida)"),
                      {"name": "Nova", "startedAt": "2026-11-01T08:00:00Z", "endedAt": "2026-11-01T09:00:00Z", "durationMinutes": 60}],
         "glucoseSamples": [{"timestamp": "2026-10-01T08:15:00Z", "glucose": 141}, {"timestamp": "2026-11-01T08:30:00Z", "glucose": 120}],
         "activitySamples": [], "interventions": export["interventions"]}
(both / "glycosport-sessions.json").write_text(json.dumps(older)); os.utime(both / "glycosport-sessions.json", (1, 1))
(both / "glycosport-sessions 2.json").write_text(json.dumps(newer))
(both / "glycosport-sessions-trencat.json").write_text("{not json")
os.environ.update(GLYCOSPORT_EXPORT=str(both), GLYCOSPORT_FIT=str(both))
path, merged, glucose = server.load()
assert path.name == "glycosport-sessions-trencat.json" or path.name == "glycosport-sessions 2.json"
assert [s["name"] for s in merged] == ["Nova", "Tirada (corregida)"], [s["name"] for s in merged]
assert len(glucose) == 9 and dict(glucose)[server.parse("2026-10-01T08:15:00Z")] == 141   # 8 old + 1 new, the shared one from the newest
assert len(merged[1]["events"]) == 1 and len(merged[1]["samples"]) == 1
assert server.tool_response({"id": "2026-10-01T08:00:00Z"})["glucosa_minima"] == 64   # the old export's glucose still counts
assert server.tool_list({})["fitxers_d_exportacio"] == 3

# Totals by month or week from the sessions, and months of Garmin's daily data in 31-day pieces.
months = {p["periode"]: p for p in server.tool_totals({})["periodes"]}
assert sorted(months) == ["2026-10", "2026-11"], months
october = months["2026-10"]
assert (october["sessions"], october["hores"], october["km"], october["desnivell_m"]) == (1, 1.0, 10.0, 120), october
assert (october["amb_glucosa"], october["amb_hipoglucemia"], october["esports"]) == (1, 1, {"córrer": 1}), october
assert months["2026-11"]["amb_hipoglucemia"] == 0 and months["2026-11"]["km"] == 0
assert [p["periode"] for p in server.tool_totals({"per": "setmana"})["periodes"]] == ["2026-S40", "2026-S44"]
server._days.clear()
before = len(calls)
trend = server.tool_trends({"mesos": 2})["periodes"]
assert trend == [{"periode": "2026-10", "dies": 2, "son_hores": 7.5, "son_puntuacio": 80, "hrv_nit_ms": 55.0, "fc_repos": 48.0, "estres_mitja": 30.0, "passos": 5000.0}], trend
assert len(calls) - before == 9, len(calls) - before   # 63 days: three pieces of at most 31 days, three calls each
assert server.tool_trends({"mesos": 2, "per": "setmana"})["periodes"][0]["periode"] == "2026-S40"
os.environ["GLYCOSPORT_EXPORT"] = str(folder / "glycosport-sessions.json")

# Heart rate settings come from Garmin unless they are set by hand, and the status tool says what was read.
assert server.max_heart_rate([]) == (190.0, "configurada") and server.rest_heart() == (55.0, "configurada")
del os.environ["GLYCOSPORT_FC_MAX"], os.environ["GLYCOSPORT_FC_REPOS"]
server._heart[:] = [{}, 0.0, 0.0]
assert server.max_heart_rate([]) == (176.0, "Garmin Connect") and server.rest_heart() == (57.0, "Garmin Connect")
garmin.request = refuse
server._heart[:] = [{}, 0.0, 0.0]
assert server.max_heart_rate([]) == (None, None) and server.rest_heart() == (60.0, "per defecte")
garmin.request = working
server._heart[:] = [{}, 0.0, 0.0]
os.environ.update(GLYCOSPORT_EXPORT=str(both), GLYCOSPORT_FIT=str(both), GARMIN_PERSONAL_API_KEY="k")
status = server.tool_status({})
assert [f.get("lectures_glucosa") for f in status["exportacions"]] == [8, 2, None] and "avis" in status["exportacions"][2], status["exportacions"]
assert status["glucosa"]["lectures"] == 9 and status["sessions"]["total"] == 2 and status["garmin"]["clau"] == "acceptada per Garmin", status
assert status["frequencia_cardiaca"] == {"maxima": 176.0, "maxima_origen": "Garmin Connect", "repos": 57.0, "repos_origen": "Garmin Connect"}
assert "CTL" in server.tool_load({})["com_llegir"]
os.environ.update(GLYCOSPORT_EXPORT=str(folder / "glycosport-sessions.json"), GLYCOSPORT_FC_MAX="190", GLYCOSPORT_FC_REPOS="55")

# Garmin's account export: one row a day, the readiness of the morning, days given as text or as milliseconds
account = Path(tempfile.mkdtemp())
os.environ["GLYCOSPORT_FIT"] = str(account)
assert "avis" in server.tool_metrics({}) and server.tool_status({})["exportacio_garmin"] is None
day = server.date.today() - timedelta(days=1)
midnight = int(datetime(day.year, day.month, day.day, tzinfo=timezone.utc).timestamp() * 1000)
with zipfile.ZipFile(account / "compte.zip", "w") as z:
    z.writestr("DI_CONNECT/DI-Connect-Metrics/TrainingReadinessDTO_1_2_3.json", json.dumps([
        {"calendarDate": str(day), "timestamp": "T08", "score": 59, "level": "MODERATE", "inputContext": "AFTER_WAKEUP_RESET"},
        {"calendarDate": str(day), "timestamp": "T15", "score": 50, "recoveryTime": 120, "inputContext": "UPDATE_REALTIME_VARIABLES"}]))
    z.writestr("DI_CONNECT/DI-Connect-Metrics/EnduranceScore_1_2_3.json",
               json.dumps([{"calendarDate": midnight, "timestamp": midnight, "overallScore": 3454}]))
    z.writestr("DI_CONNECT/DI-Connect-Metrics/TrainingReadinessDTO_0_1_3.json", json.dumps([{"calendarDate": "2026-10-01", "timestamp": "T07", "score": 80}]))
    z.writestr("DI_CONNECT/DI-Connect-Metrics/MetricsAcuteTrainingLoad_0_1_3.json", json.dumps([
        {"calendarDate": "2026-09-30", "timestamp": 1, "dailyTrainingLoadAcute": 200}, {"calendarDate": "2026-10-01", "timestamp": 2, "dailyTrainingLoadAcute": 999}]))
    z.writestr("DI_CONNECT/DI-Connect-User/TrainingReadinessDTO_profile.json", json.dumps([{"calendarDate": str(day), "score": 1}]))
(account / "trencat.zip").write_bytes(b"no")
metrics = server.tool_metrics({"dies": 7})
assert metrics["dies"] == [{"dia": str(day), "preparacio": 59, "preparacio_nivell": "MODERATE", "recuperacio_min": 120,
                            "resistencia": 3454}] and metrics["dades_fins"] == str(day), metrics
assert server.tool_status({})["exportacio_garmin"] == {"dies": 3, "fins": str(day)}
# ...and on each session: the readiness of that morning and the load of the day before, not the day's own
assert server.tool_response({"id": "2026-10-01T08:00:00Z"})["garmin_abans"] == {"preparacio": 80, "carrega_aguda_dia_abans": 200}
p = server.tool_patterns({})
assert p["per_preparacio"] == {"alta (≥75)": {"sessions": 1, "amb_hipoglucemia": 1, "canvi_per_hora_mitja": -60}}, p["per_preparacio"]
assert p["sessions"][0]["carrega_aguda_dia_abans"] == 200 and "preparacio" in p["correlacio_amb_canvi_per_hora"]

# The panel: a page made from the same tools, with its charts, and nothing loaded from the network.
import panell
assert panell.ticks(-238, 122) == [-300, -200, -100, 0, 100, 200] and panell.ticks(5, 5)[0] == 5 and panell.num(-0.2, sign=True) == "0" and panell.num(-37.4, sign=True) == "−37"
html_page = panell.page()
assert html_page.count("<svg") >= 3 and "Només descriptiu" in html_page and "http" not in html_page, html_page.count("<svg")
assert "Preparació alta (≥75) · 1 ses." in html_page and "<td>2026" not in html_page

tools = server.handle({"method": "tools/list"})["tools"]
assert (server.SPORTS[12], server.SPORTS[21], server.SPORTS[31]) == ("esquí de fons", "bicicleta elèctrica", "escalada")
assert len(tools) == 14 and all(x["annotations"] == {"readOnlyHint": True} for x in tools)
print("ok")
