"""Smallest check that fails if the glucose analysis breaks: python3 test_server.py"""
import json, os, tempfile
import server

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
with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
    json.dump(export, f)
os.environ["GLYCOSPORT_EXPORT"] = f.name

r = server.tool_response({"id": "2026-10-01T08:00:00Z"})
assert r["glucosa_inici"] == 160 and r["glucosa_final"] == 100, r
assert r["glucosa_minima"] == 64 and r["minuts_fins_al_minim"] == 45, r
assert r["esport"] == "córrer" and r["distancia_km"] == 10.0, r
assert r["hipoglucemies"] == [{"inici": "2026-10-01T08:40:00Z", "minuts": 10, "minim": 64}], r["hipoglucemies"]
assert r["anotacions"][0]["glucosa"] == 68 and r["anotacions"][0]["glucosa_15_min"] == 80 and r["anotacions"][0]["glucosa_30_min"] == 100, r["anotacions"]
assert r["durant"]["per_sota_pct"] == 29, r["durant"]   # 2 of 7 readings below 70
reply = server.handle({"method": "tools/call", "params": {"name": "resposta_glucosa", "arguments": {"id": "2001-01-01"}}})
assert reply["isError"]
print("ok")
