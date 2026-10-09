"""Smallest check that fails if the analysis breaks: python3 test_server.py"""
import json, os, struct, tempfile
from datetime import datetime, timezone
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
print("ok")
