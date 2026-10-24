#!/usr/bin/env python3
"""Writes a Glycosport "full JSON" export with demo data for the web page's phone screenshots:
two runs a few days back (a 60-minute long run with a 20 g CH entry, a 45-minute run) and
24 hours of glucose up to now. Nothing in it is real health data.

iPhone simulator: copy it to the app's Documents as glycosport-demo.json and launch with
-demoImport -demoReading -demoConnected. Android: import it from Ajustos.
Usage: python3 store/tools/make-demo-export.py out.json
"""
import json
import math
import sys
import uuid
from datetime import datetime, timedelta, timezone

now = datetime.now(timezone.utc).replace(second=0, microsecond=0)
iso = lambda d: d.strftime("%Y-%m-%dT%H:%M:%SZ")


def local_day(days_back, hour, minute):
    """A start time in Barcelona local time (UTC+2 in October), a few days back."""
    d = (now + timedelta(hours=2) - timedelta(days=days_back)).replace(hour=hour, minute=minute)
    return d - timedelta(hours=2)


def glucose_at(t):
    """A smooth, plausible day curve in mg/dL: mostly 100-160, one high after a meal, one low at dawn."""
    h = (t - now).total_seconds() / 3600
    g = 128 + 18 * math.sin(h / 2.3) + 32 * math.exp(-((h + 12.5) / 1.2) ** 2) - 34 * math.exp(-((h + 3.6) / 1.1) ** 2) - 16 * math.exp(-(h / 1.5) ** 2)
    return round(g)


samples, glucose, interventions, sessions = [], [], [], []


def run(name, start, minutes, climb, carbs_at=None, glucose_from=152, glucose_step=-0.5):
    def altitude(m):   # out and back over one long climb, with rolling bumps on the way
        x = min(max(m / minutes, 0.0), 1.0)
        return 140 + climb * (math.sin(math.pi * x) ** 1.4 + 0.16 * math.sin(11 * x + 0.6) + 0.08 * math.sin(23 * x + 2.1))
    ascent = 0.0
    for m in range(minutes + 1):
        t = start + timedelta(minutes=m)
        alt, slope = altitude(m), altitude(m + 1) - altitude(m)
        if m:
            ascent += max(0.0, alt - altitude(m - 1))
        power = round(max(165, 225 + 3.2 * slope + 10 * math.sin(m / 3.1)))   # harder going up
        hr = round(122 + 16 * (1 - math.exp(-m / 6)) + 0.12 * (power - 225) + 3 * math.sin(m / 4.3))
        samples.append({
            "timestamp": iso(t), "startTimestamp": iso(start), "timerState": 3 if m == minutes else 1,
            "elapsedMilliseconds": m * 60_000, "sport": 1, "heartRate": hr,
            "power": power,   # running power: a smooth intensity line
            "speed": round(3.0 - 0.05 * slope, 2), "distance": round(m * 176.0, 1),
            "altitude": round(alt, 1), "totalAscent": round(ascent, 1), "temperature": 16.0,
        })
    for k in range(-2, minutes // 5 + 13):   # from 10 min before to an hour after, every 5 min
        t = start + timedelta(minutes=5 * k)
        bump = 30 if carbs_at is not None and 5 * k > carbs_at else 0
        glucose.append({"timestamp": iso(t), "glucose": round(glucose_from + glucose_step * 5 * max(k, 0) + bump * (1 - math.exp(-(5 * k - (carbs_at or 0)) / 15)))})
    if carbs_at is not None:
        interventions.append({"id": str(uuid.uuid4()).upper(), "sessionStart": iso(start),
                              "timestamp": iso(start + timedelta(minutes=carbs_at)),
                              "kind": "carbohydrates", "amount": 20, "source": "garmin"})
    sessions.append({"name": name, "startedAt": iso(start), "endedAt": iso(start + timedelta(minutes=minutes)),
                     "durationMinutes": minutes})


run("Tirada llarga a Collserola", local_day(3, 8, 30), 60, 260, carbs_at=25)
run("Cursa", local_day(5, 18, 40), 45, 90, glucose_from=158, glucose_step=-0.35)
for k in range(24 * 12 + 1):
    t = now - timedelta(minutes=6 + 5 * k)   # the last reading 6 minutes old, as CareLink delivers it
    glucose.append({"timestamp": iso(t), "glucose": glucose_at(t)})

glucose.sort(key=lambda s: s["timestamp"])
out = {"version": 1, "activitySamples": samples, "glucoseSamples": glucose,
       "sessions": sessions, "interventions": interventions}
assert all(60 <= s["glucose"] <= 250 for s in glucose)
json.dump(out, open(sys.argv[1], "w"), indent=1)
print(sys.argv[1], len(samples), "samples,", len(glucose), "glucose,", len(sessions), "sessions")
