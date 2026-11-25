#!/usr/bin/env python3
"""Glycosport MCP server: glucose analysis of sport sessions, with Garmin FIT detail.

Reads the JSON that Glycosport exports (Settings → Export sessions → full JSON)
and, optionally, Garmin activity FIT files (Garmin Connect → activity → Export
original). With a Garmin personal API key (see garmin.py) it downloads those files
itself and reads the daily data (sleep, HRV, stress, Body Battery). It describes how glucose responded to each session alongside effort,
heart rate, temperature, power and HRV. It never suggests doses or treatment.

No dependencies: plain Python 3.9+, MCP over stdio (newline-delimited JSON-RPC).

Environment:
  GLYCOSPORT_EXPORT   .json export, or folder (every glycosport-sessions*.json added up); default ~/Downloads
  GLYCOSPORT_FIT      folder with .fit/.zip activity files; default: the export's folder
  GLYCOSPORT_FC_MAX   maximum heart rate (default: the one set in Garmin Connect, else the highest seen)
  GLYCOSPORT_FC_REPOS resting heart rate (default: the one set in Garmin Connect, else 60)
"""
import contextlib
import json
import math
import os
import sys
import time
import urllib.error
import zipfile
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

import fit
import garmin

LOW, HIGH = 70, 180
AFTER = timedelta(hours=1)
MATCH = timedelta(minutes=3)          # a FIT and a Glycosport session are the same activity
SPORTS = {   # Garmin's sport codes (Activity.SPORT_* in the Connect IQ SDK, the same as in the FIT file)
    0: "genèric", 1: "córrer", 2: "ciclisme", 3: "transició", 4: "aparells de gimnàs", 5: "natació", 6: "bàsquet",
    7: "futbol", 8: "tennis", 10: "entrenament", 11: "caminar", 12: "esquí de fons", 13: "esquí alpí", 14: "surf de neu",
    15: "rem", 16: "alpinisme", 17: "senderisme", 18: "multiesport", 19: "piragüisme", 21: "bicicleta elèctrica",
    25: "golf", 27: "equitació", 30: "patinatge en línia", 31: "escalada", 32: "vela", 33: "patinatge sobre gel",
    35: "raquetes de neu", 37: "surf de rem", 38: "surf", 41: "caiac", 43: "surf de vela", 44: "surf d'estel",
    47: "boxa", 62: "HIIT", 64: "raqueta", 67: "meditació"}
ZONES = [(0.5, 0.6), (0.6, 0.7), (0.7, 0.8), (0.8, 0.9), (0.9, 9)]   # % of maximum heart rate, Garmin default


def parse(ts):
    """ISO text (iPhone export) or epoch seconds (Android export)."""
    if isinstance(ts, (int, float)):
        return datetime.fromtimestamp(ts, timezone.utc)
    return datetime.fromisoformat(ts.replace("Z", "+00:00"))


# The Android export writes short keys; read them under the iPhone's names.
ANDROID_KEYS = {"ts": "timestamp", "start": "startTimestamp", "state": "timerState", "elapsed": "elapsedMilliseconds",
                "hr": "heartRate", "zone": "heartRateZone", "pwr": "power", "spd": "speed", "cad": "cadence",
                "dist": "distance", "alt": "altitude", "asc": "totalAscent", "temp": "temperature",
                "sg": "glucose", "sgts": "glucoseTimestamp"}


def long_keys(row):
    return {ANDROID_KEYS.get(k, k): v for k, v in row.items()}


def iso(dt):
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def r1(x):
    return None if x is None else round(x, 1)


# --- Data ------------------------------------------------------------------

def export_paths():
    """The export files, oldest first: the one named, or every glycosport-sessions*.json in the folder."""
    path = Path(os.environ.get("GLYCOSPORT_EXPORT", "~/Downloads")).expanduser()
    if path.is_dir():
        files = sorted(path.glob("glycosport-sessions*.json"), key=lambda p: p.stat().st_mtime)
        if not files:
            raise FileNotFoundError(f"No hi ha cap glycosport-sessions*.json a {path}")
        return files
    return [path]


_export_cache = {}


def read_export(path):
    """One export's readings, samples, annotations and sessions, each keyed by what makes it the
    same row in another export. Parsed once per file version."""
    key = (str(path), path.stat().st_mtime)
    if key not in _export_cache:
        data = json.loads(path.read_text())
        glucose = {parse(g["timestamp"]): g["glucose"] for g in map(long_keys, data.get("glucoseSamples", []))}
        samples, events = {}, {}
        for s in map(long_keys, data.get("activitySamples", [])):
            start = parse(s["startTimestamp"]) if s.get("startTimestamp") else None
            samples[(parse(s["timestamp"]), start)] = dict(s, _t=parse(s["timestamp"]), _start=start)
        for e in map(long_keys, data.get("interventions", [])):
            events[(parse(e["timestamp"]), e.get("kind"), e.get("amount"))] = dict(
                e, _t=parse(e["timestamp"]), _start=parse(e["sessionStart"]))
        _export_cache[key] = glucose, samples, events, {parse(s["startedAt"]): s for s in data.get("sessions", [])}
    return _export_cache[key]


def read_exports(paths):
    """Every export added up. The app keeps the detail of a few months only, so an older export holds
    what a newer one has dropped; where two files have the same reading or session, the newest wins."""
    total, read = ({}, {}, {}, {}), 0
    for path in paths:
        try:
            parts = read_export(path)
        except (OSError, ValueError, KeyError):
            continue   # one unreadable file must not hide the others
        read += 1
        for kept, part in zip(total, parts):
            kept.update(part)
    if not read:
        raise ValueError(f"No s'ha pogut llegir cap exportació de Glycosport ({paths[-1].name}).")
    glucose, samples, events, sessions = total
    return sorted(glucose.items()), list(samples.values()), list(events.values()), list(sessions.values())


_fit_cache = {}


def fit_activities(folder):
    """Every activity in the folder's .fit/.zip files, parsed once per file version."""
    out = []
    if not folder.is_dir():
        return out
    for path in sorted(list(folder.glob("*.fit")) + list(folder.glob("*.FIT")) + list(folder.glob("*.zip"))):
        key = (str(path), path.stat().st_mtime)
        if key not in _fit_cache:
            parsed = []
            try:
                for payload in fit.fit_files(path.read_bytes()):
                    try:
                        parsed.append(dict(fit.read(payload), file=path.name))
                    except fit.FitError:
                        pass
            except Exception:
                pass  # not a FIT archive
            _fit_cache[key] = parsed
        out += _fit_cache[key]
    return out


METRICS = {   # file of Garmin's account export (DI-Connect-Metrics) -> our name for each field read from it
    "TrainingReadinessDTO": {"preparacio": "score", "preparacio_nivell": "level", "recuperacio_min": "recoveryTime",
                             "hrv_setmanal_ms": "hrvWeeklyAverage"},
    "MetricsAcuteTrainingLoad": {"carrega_aguda": "dailyTrainingLoadAcute", "carrega_cronica": "dailyTrainingLoadChronic",
                                 "rati_carrega": "dailyAcuteChronicWorkloadRatio", "rati_carrega_estat": "acwrStatus"},
    "TrainingHistory": {"estat_entrenament": "trainingStatus"},
    "EnduranceScore": {"resistencia": "overallScore"},
    "RunRacePredictions": {"cursa_5k_s": "raceTime5K", "cursa_10k_s": "raceTime10K", "mitja_marato_s": "raceTimeHalf",
                           "marato_s": "raceTimeMarathon"},
    "MetricsHeatAltitudeAcclimation": {"aclimatacio_calor_pct": "heatAcclimationPercentage",
                                       "aclimatacio_altitud_m": "altitudeAcclimation"},
}
_metrics_cache = {}


def garmin_metrics():
    """Day -> the figures only Garmin's account export has, from every export .zip in the FIT folder (the newest wins)."""
    days = {}
    for path in sorted(garmin.folder().glob("*.zip"), key=lambda p: p.stat().st_mtime):
        key = (str(path), path.stat().st_mtime)
        if key not in _metrics_cache:
            found = {}
            try:
                with zipfile.ZipFile(path) as archive:
                    for name in sorted(archive.namelist()):
                        fields = METRICS.get(name.rsplit("/", 1)[-1].split("_")[0]) if "DI-Connect-Metrics/" in name else None
                        if not fields:
                            continue
                        # several rows a day: the last one counts, and for the readiness the one on waking up
                        for row in sorted(json.loads(archive.read(name)), key=lambda r: (
                                r.get("inputContext") == "AFTER_WAKEUP_RESET", str(r.get("timestamp")))):
                            day = row.get("calendarDate")
                            if isinstance(day, (int, float)):   # some files give the day as milliseconds
                                day = datetime.fromtimestamp(day / 1000, timezone.utc).date().isoformat()
                            if day:
                                found.setdefault(day, {}).update(
                                    {ours: row[theirs] for ours, theirs in fields.items() if row.get(theirs) is not None})
            except (OSError, ValueError, AttributeError, zipfile.BadZipFile):
                pass  # not an account export, or one that cannot be read
            _metrics_cache[key] = found
        for day, values in _metrics_cache[key].items():
            days.setdefault(day, {}).update(values)
    return days


_synced = 0.0
_garmin_errors = {}   # what failed ("baixada", "nit") -> a note for the user, until it works again


def garmin_problem(error):
    code = error.code if isinstance(error, urllib.error.HTTPError) else None
    if code == 429:
        return "Garmin ha tallat per massa peticions; torna-ho a provar d'aquí a un minut."
    if code in (401, 403):
        return "Garmin no accepta la clau (caducada o esborrada): desa'n una de nova amb `python3 garmin.py clau`."
    return f"Garmin no ha respost ({error})."


def stale(glucose, moment):
    """A note when the export's glucose ends before this moment."""
    if glucose and moment > glucose[-1][0]:
        return (f"L'exportació de Glycosport només té glucosa fins al {glucose[-1][0].astimezone():%Y-%m-%d}: "
                "exporta de nou des de l'app (Ajustos → Exportar sessions → JSON complet).")


def sync_garmin():
    """New Garmin activities into the FIT folder, at most once an hour. Never fails a tool:
    without a key or a connection the files already there are used."""
    global _synced
    if time.time() - _synced < 3600:
        return
    _synced = time.time()
    try:
        with contextlib.redirect_stdout(sys.stderr):   # stdout is the MCP channel
            garmin.download(30)
        _garmin_errors.pop("baixada", None)
    except RuntimeError:
        pass   # no key: the files are saved by hand
    except Exception as error:
        _garmin_errors["baixada"] = "Les activitats noves de Garmin no s'han pogut baixar. " + garmin_problem(error)


def load():
    path = export_paths()[-1]
    glucose, samples, events, exported = read_exports(export_paths())
    sync_garmin()
    fits = fit_activities(Path(os.environ.get("GLYCOSPORT_FIT", str(path.parent))).expanduser())
    fits = list({f["start"]: f for f in fits}.values())   # the same activity as .zip and .fit counts once

    sessions = []
    for s in exported:
        start = parse(s["startedAt"])
        end = parse(s["endedAt"]) if s.get("endedAt") else start + timedelta(minutes=s.get("durationMinutes", 0))
        match = next((f for f in fits if abs(f["start"] - start) <= MATCH), None)
        sessions.append({
            "id": iso(start), "name": s.get("name", ""), "start": start, "end": end,
            "minutes": s.get("durationMinutes") or round((end - start).total_seconds() / 60),
            "samples": [x for x in samples if x["_start"] and abs((x["_start"] - start).total_seconds()) < 120],
            "events": sorted((e for e in events if abs((e["_start"] - start).total_seconds()) < 120), key=lambda e: e["_t"]),
            "hrv": {k: s[k] for k in ("previousNightHRV", "initialHRV", "finalHRV", "averageHRV") if s.get(k) is not None},
            "fit": match,
        })
    # Garmin activities recorded without the Data Field still count for load and glucose.
    for f in fits:
        if any(s["fit"] is f for s in sessions):
            continue
        seconds = f["summary"].get("temps_s") or (
            (f["records"][-1]["t"] - f["start"]).total_seconds() if f["records"] else 0)
        sport = SPORTS.get(int(f["summary"]["sport"])) if "sport" in f["summary"] else None
        sessions.append({"id": iso(f["start"]), "name": f"Garmin · {sport or 'activitat'}", "start": f["start"],
                         "end": f["start"] + timedelta(seconds=seconds), "minutes": round(seconds / 60),
                         "samples": [], "events": [], "hrv": {}, "fit": f})
    sessions.sort(key=lambda s: s["start"], reverse=True)
    return path, sessions, glucose


# --- Effort (heart rate, temperature, power, HRV) -----------------------------

def heart_series(session):
    """[(time, bpm)] from the FIT when there is one, else from the Data Field samples."""
    if session["fit"]:
        return [(r["t"], r["fc"]) for r in session["fit"]["records"] if r.get("fc")]
    return [(s["_t"], s["heartRate"]) for s in session["samples"] if s.get("heartRate")]


_heart = [{}, 0.0, 0.0]   # Garmin's heart settings, when they were asked for, and how long they hold


def garmin_heart():
    """Maximum and resting heart rate as set in Garmin Connect, asked for every 6 h at most.
    Empty without a key or a connection (asked again after a minute)."""
    if time.time() - _heart[1] > _heart[2]:
        try:
            _heart[:] = [garmin.heart_settings(), time.time(), 6 * 3600]
        except Exception:
            _heart[:] = [{}, time.time(), 60]
    return _heart[0]


def max_heart_rate(sessions):
    # shortcut: zones stay at 50-60-70-80-90 % of the maximum, Garmin's default; read the zone floors
    # from the same call if someone sets their own
    if os.environ.get("GLYCOSPORT_FC_MAX"):
        return float(os.environ["GLYCOSPORT_FC_MAX"]), "configurada"
    if garmin_heart().get("fc_maxima"):
        return float(garmin_heart()["fc_maxima"]), "Garmin Connect"
    seen = [bpm for s in sessions for _, bpm in heart_series(s)]
    return (float(max(seen)), "la més alta registrada") if seen else (None, None)


def rest_heart():
    if os.environ.get("GLYCOSPORT_FC_REPOS"):
        return float(os.environ["GLYCOSPORT_FC_REPOS"]), "configurada"
    if garmin_heart().get("fc_repos"):
        return float(garmin_heart()["fc_repos"]), "Garmin Connect"
    return 60.0, "per defecte"


def rest_heart_rate():
    return rest_heart()[0]


def trimp(series, hr_max, hr_rest):
    """Banister TRIMP: minutes weighted by heart-rate reserve."""
    total = 0.0
    for (t0, bpm), (t1, _) in zip(series, series[1:]):
        minutes = min((t1 - t0).total_seconds(), 120) / 60
        reserve = max(0.0, min(1.0, (bpm - hr_rest) / max(hr_max - hr_rest, 1)))
        total += minutes * reserve * 0.64 * math.exp(1.92 * reserve)
    return total


def effort(session, hr_max):
    series = heart_series(session)
    out = {}
    if series:
        bpm = [b for _, b in series]
        out["fc_mitjana"] = round(sum(bpm) / len(bpm))
        out["fc_maxima"] = max(bpm)
        if hr_max:
            seconds = [0.0] * len(ZONES)
            for (t0, b), (t1, _) in zip(series, series[1:]):
                share = b / hr_max
                for z, (low, high) in enumerate(ZONES):
                    if low <= share < high:
                        seconds[z] += min((t1 - t0).total_seconds(), 120)
            out["minuts_per_zona"] = {f"Z{z + 1}": round(s / 60) for z, s in enumerate(seconds)}
            out["trimp"] = round(trimp(series, hr_max, rest_heart_rate()))
    records = session["fit"]["records"] if session["fit"] else []
    temps = [r["temperatura"] for r in records if r.get("temperatura") is not None] or \
            [s["temperature"] for s in session["samples"] if s.get("temperature") is not None]
    if temps:
        out["temperatura_c"] = {"mitjana": r1(sum(temps) / len(temps)), "minima": min(temps), "maxima": max(temps)}
    power = [r["potencia"] for r in records if r.get("potencia")]
    if power:
        out["potencia_mitjana_w"] = round(sum(power) / len(power))
    drift = decoupling(records)
    if drift is not None:
        out["desacoblament_pct"] = drift
    if session["fit"]:
        summary = session["fit"]["summary"]
        if summary.get("distancia_m"):
            out["distancia_km"] = round(summary["distancia_m"] / 1000, 2)
        if summary.get("desnivell_m"):
            out["desnivell_positiu_m"] = round(summary["desnivell_m"])
        for key in ("efecte_aerobic", "efecte_anaerobic", "calories"):
            if summary.get(key) is not None:
                out[key] = summary[key]
        variability = fit.hrv(session["fit"]["rr"])
        if variability:
            out["hrv_rmssd"] = variability
        out["fitxer_fit"] = session["fit"]["file"]
    return out


def decoupling(records):
    """Aerobic decoupling: drop of output (power, else speed) per heartbeat from the first to the second half."""
    usable = [r for r in records if r.get("fc") and (r.get("potencia") or r.get("velocitat_ms"))]
    if len(usable) < 2 or (usable[-1]["t"] - usable[0]["t"]) < timedelta(minutes=40):
        return None
    key = "potencia" if any(r.get("potencia") for r in usable) else "velocitat_ms"
    half = len(usable) // 2
    ratio = lambda rows: sum(r.get(key) or 0 for r in rows) / sum(r["fc"] for r in rows)
    first, second = ratio(usable[:half]), ratio(usable[half:])
    return round((first - second) / first * 100, 1) if first else None


# --- Glucose ---------------------------------------------------------------

def window(glucose, start, end):
    return [(t, g) for t, g in glucose if start <= t <= end]


def nearest(glucose, at, within=timedelta(minutes=10)):
    best = min(glucose, key=lambda g: abs(g[0] - at), default=None)
    return best if best and abs(best[0] - at) <= within else None


def ranges(points):
    if not points:
        return None
    n = len(points)
    return {"en_rang_pct": round(100 * sum(LOW <= g <= HIGH for _, g in points) / n),
            "per_sota_pct": round(100 * sum(g < LOW for _, g in points) / n),
            "per_sobre_pct": round(100 * sum(g > HIGH for _, g in points) / n)}


def lows(points):
    episodes, current = [], None
    for t, g in points:
        if g < LOW:
            if current is None:
                current = {"inici": iso(t), "minim": g, "_from": t, "_to": t}
            current["minim"] = min(current["minim"], g)
            current["_to"] = t
        elif current:
            episodes.append(current)
            current = None
    if current:
        episodes.append(current)
    return [{"inici": e["inici"], "minuts": round((e["_to"] - e["_from"]).total_seconds() / 60) + 5, "minim": e["minim"]}
            for e in episodes]


def sport_of(session):
    if session["fit"] and "sport" in session["fit"]["summary"]:
        code = int(session["fit"]["summary"]["sport"])
    elif session["samples"]:
        code = max(session["samples"], key=lambda x: x["_t"]).get("sport")
    else:
        return None
    return SPORTS.get(code, f"codi {code}")


_days = {}   # local date -> Garmin's row for that day ({} when it has none); past days do not change
_days_failed = 0.0
NIGHT = ("son_hores", "son_puntuacio", "hrv_nit_ms", "hrv_estat", "fc_repos")
MORNING = ("preparacio", "preparacio_nivell", "recuperacio_min", "hrv_setmanal_ms")   # read on waking up, before the session


def garmin_day(day):
    """Garmin's daily data for a local date: the sleep of the night before (Garmin files a night under
    the day you wake up), its HRV and the resting heart rate. Empty without a key or a connection."""
    # shortcut: nothing older than a year is asked for, raise it if longer histories need the sleep
    global _days_failed
    if (day not in _days and date.today() - timedelta(days=365) <= day <= date.today()
            and time.time() - _days_failed > 60):   # after an error (Garmin allows 100 calls in a row) wait a minute
        try:
            first = day - timedelta(days=30)   # sessions are read newest first: one call covers the month before
            rows = {row["dia"]: row for row in garmin.daily(first, day)}
            for k in range(31):
                d = first + timedelta(days=k)
                if d < date.today():
                    _days.setdefault(d, rows.get(d.isoformat(), {}))
            _garmin_errors.pop("nit", None)
            return rows.get(day.isoformat(), {})
        except RuntimeError:
            return {}   # no key
        except Exception as error:
            _days_failed = time.time()
            _garmin_errors["nit"] = "Sense les dades de la nit abans. " + garmin_problem(error)
            return {}
    return _days.get(day, {})


def garmin_range(since, until):
    """Garmin's daily rows by local date from since to until, asked for in pieces of 31 days
    (Garmin's limit) and kept in memory for the days that are over."""
    rows, end = {}, until
    while end >= since:
        start = max(since, end - timedelta(days=30))
        span = [start + timedelta(days=k) for k in range((end - start).days + 1)]
        if any(d not in _days for d in span):
            fresh = {row["dia"]: row for row in garmin.daily(start, end)}
            for d in span:
                rows[d] = fresh.get(d.isoformat(), {})
                if d < date.today():
                    _days[d] = rows[d]
        else:
            rows.update({d: _days[d] for d in span})
        end = start - timedelta(days=1)
    return rows


def period(day, per):
    """The month, or the week from Monday to Sunday, a date falls in, as a label that sorts."""
    if per == "setmana":
        year, week, _ = day.isocalendar()
        return f"{year}-S{week:02d}"
    return f"{day:%Y-%m}"


def span_of(args, most):
    """(week or month, first day) asked for by a tool: `per` and `mesos`."""
    months = max(1, min(int(args.get("mesos", 6)), most))
    return ("setmana" if args.get("per") == "setmana" else "mes"), date.today() - timedelta(days=31 * months)


def response(session, glucose, hr_max):
    start, end = session["start"], session["end"]
    out = {"sessio": session["id"], "nom": session["name"], "minuts": session["minutes"], "esport": sport_of(session)}
    out["esforç"] = effort(session, hr_max)
    night = garmin_day(start.astimezone().date())   # the computer's time zone stands for the user's
    if any(night.get(k) is not None for k in NIGHT):
        out["nit_abans_garmin"] = {k: night[k] for k in NIGHT if night.get(k) is not None}
    elif "nit" in _garmin_errors:
        out["avis_garmin"] = _garmin_errors["nit"]
    # from the account export: that morning's figures, and the load of the day before (the day's own includes this session)
    metrics, day = garmin_metrics(), start.astimezone().date()
    before = {**{k: metrics.get(str(day), {}).get(k) for k in MORNING},
              "carrega_aguda_dia_abans": metrics.get(str(day - timedelta(days=1)), {}).get("carrega_aguda")}
    if any(v is not None for v in before.values()):
        out["garmin_abans"] = {k: v for k, v in before.items() if v is not None}
    if not session["fit"] and session["samples"]:
        last = max(session["samples"], key=lambda x: x["_t"])
        if (last.get("distance") or 0) >= 50:
            out["esforç"]["distancia_km"] = round(last["distance"] / 1000, 2)
        if last.get("totalAscent"):
            out["esforç"]["desnivell_positiu_m"] = round(last["totalAscent"])
    if session["hrv"]:
        out["hrv_glycosport_ms"] = session["hrv"]
    during = window(glucose, start, end)
    first = nearest(glucose, start)
    if first and first not in during:
        during = [first] + during  # the reading in force when the session started
    if not during:
        out["avis"] = " ".join(filter(None, ["No hi ha glucosa registrada durant aquesta sessió.", stale(glucose, start)]))
        return out
    after = window(glucose, end, end + AFTER)
    low_t, low_g = min(during, key=lambda p: p[1])
    start_g, end_g = during[0][1], during[-1][1]
    out.update({
        "glucosa_inici": start_g,
        "glucosa_final": end_g,
        "glucosa_minima": low_g,
        "minuts_fins_al_minim": max(0, round((low_t - start).total_seconds() / 60)),
        "canvi_total": end_g - start_g,
        "canvi_per_hora": round((end_g - start_g) / max(session["minutes"], 1) * 60),
        "canvi_fins_al_minim_mgdl_min": round((low_g - start_g) / max((low_t - start).total_seconds() / 60, 1), 2),
        "durant": ranges(during),
        "hora_despres": ranges(after),
        "hipoglucemies": lows(during + after),
    })
    events = []
    for e in session["events"]:
        at = nearest(glucose, e["_t"])
        later = {m: nearest(glucose, e["_t"] + timedelta(minutes=m)) for m in (15, 30)}
        carbs = e["kind"] == "carbohydrates"
        events.append({"tipus": "CH" if carbs else "insulina", "quantitat": e["amount"], "unitat": "g" if carbs else "U",
                       "minut": round((e["_t"] - start).total_seconds() / 60),
                       "glucosa": at[1] if at else None,
                       "glucosa_15_min": later[15][1] if later[15] else None,
                       "glucosa_30_min": later[30][1] if later[30] else None})
    if events:
        out["anotacions"] = events
        out["ch_total_g"] = sum(e["quantitat"] for e in events if e["tipus"] == "CH")
    return out


def find(sessions, ident):
    for s in sessions:
        if s["id"] == ident:
            return s
    target = parse(ident if "T" in ident else ident + "T00:00:00Z")
    match = min(sessions, key=lambda s: abs(s["start"] - target), default=None)
    if match and abs(match["start"] - target) <= timedelta(minutes=5):
        return match
    raise ValueError(f"No hi ha cap sessió que comenci a {ident}. Fes servir llista_sessions per veure els identificadors.")


# --- Load over time and patterns -----------------------------------------------

def daily_load(sessions, hr_max):
    days = {}
    for s in sessions:
        series = heart_series(s)
        if series and hr_max:
            day = s["start"].astimezone().date()
            days[day] = days.get(day, 0.0) + trimp(series, hr_max, rest_heart_rate())
    return days


def load_jump(days, today):
    """The last 7 days of load against the weekly mean of the 4 weeks before them."""
    span = lambda first, last: sum(days.get(today - timedelta(days=k), 0.0) for k in range(first, last))
    week, usual = span(0, 7), span(7, 35) / 4
    return {"ultims_7_dies": round(week), "mitjana_setmanal_4_setmanes_abans": round(usual),
            "ratio": round(week / usual, 2) if usual else None}


CURVE = ((5, "5 s"), (30, "30 s"), (60, "1 min"), (300, "5 min"), (1200, "20 min"), (3600, "60 min"))


def power_curve(records):
    """Best mean power per duration in one activity, over elapsed time. Each reading holds until the
    next one, for 10 s at most; the rest of a longer gap counts as stopped (0 W)."""
    rows = [r for r in records if r.get("potencia") is not None]
    total = [0.0]   # running sum of one value per second
    for now, after in zip(rows, rows[1:] + [None]):
        gap = round((after["t"] - now["t"]).total_seconds()) if after else 1
        for k in range(max(gap, 1)):
            total.append(total[-1] + (now["potencia"] if k < 10 else 0.0))
    return {seconds: max(total[i + seconds] - total[i] for i in range(len(total) - seconds)) / seconds
            for seconds, _ in CURVE if len(total) > seconds}


def baseline(rows, today, key):
    """Today's value of a daily figure next to the person's own last weeks (at least 7 earlier days)."""
    now = next((r.get(key) for r in rows if r["dia"] == today), None)
    past = [r[key] for r in rows if r["dia"] != today and r.get(key) is not None]
    if now is None:
        return None
    if len(past) < 7:
        return {"avui": now}
    mean = sum(past) / len(past)
    return {"avui": now, "mitjana": round(mean, 1), "minim": min(past), "maxim": max(past), "dies": len(past),
            "diferencia_pct": round((now - mean) / mean * 100) if mean else None}


def pearson(xs, ys):
    pairs = [(x, y) for x, y in zip(xs, ys) if x is not None and y is not None]
    if len(pairs) < 5:
        return None
    mx = sum(x for x, _ in pairs) / len(pairs)
    my = sum(y for _, y in pairs) / len(pairs)
    sxy = sum((x - mx) * (y - my) for x, y in pairs)
    sx = math.sqrt(sum((x - mx) ** 2 for x, _ in pairs))
    sy = math.sqrt(sum((y - my) ** 2 for _, y in pairs))
    return round(sxy / (sx * sy), 2) if sx and sy else None


# --- Tools -----------------------------------------------------------------

def tool_list(args):
    path, sessions, glucose = load()
    since = parse(args["des_de"] + ("" if "T" in args["des_de"] else "T00:00:00Z")) if args.get("des_de") else None
    until = parse(args["fins"] + ("" if "T" in args["fins"] else "T23:59:59Z")) if args.get("fins") else None
    rows = [{"id": s["id"], "nom": s["name"], "minuts": s["minutes"], "esport": sport_of(s),
             "font": "Glycosport + FIT" if s["fit"] and s["samples"] else ("FIT" if s["fit"] else "Glycosport"),
             "anotacions": len(s["events"])}
            for s in sessions if (not since or s["start"] >= since) and (not until or s["start"] <= until)]
    notes = [stale(glucose, max(s["start"] for s in sessions)) if sessions else None, _garmin_errors.get("baixada")]
    return {"exportacio": str(path), "fitxers_d_exportacio": len(export_paths()),
            **({"avisos": [n for n in notes if n]} if any(notes) else {}),
            "sessions": rows[: int(args.get("limit", 50))]}


def tool_response(args):
    _, sessions, glucose = load()
    hr_max, source = max_heart_rate(sessions)
    out = response(find(sessions, args["id"]), glucose, hr_max)
    out["fc_maxima_usada"] = {"valor": hr_max, "origen": source, "fc_repos": rest_heart()[0], "fc_repos_origen": rest_heart()[1]}
    return out


def tool_session(args):
    _, sessions, glucose = load()
    hr_max, _ = max_heart_rate(sessions)
    s = find(sessions, args["id"])
    out = response(s, glucose, hr_max)
    heart = heart_series(s)
    curve = []
    for t, g in window(glucose, s["start"], s["end"] + AFTER):
        row = {"minut": round((t - s["start"]).total_seconds() / 60), "glucosa": g}
        near = [b for ht, b in heart if abs((ht - t).total_seconds()) <= 150]
        if near:
            row["fc"] = round(sum(near) / len(near))
        curve.append(row)
    out["corba"] = curve
    return out


def tool_compare(args):
    _, sessions, glucose = load()
    hr_max, _ = max_heart_rate(sessions)
    picked = [find(sessions, i) for i in args["ids"]] if args.get("ids") else sessions[: int(args.get("ultimes", 5))]
    return {"sessions": [response(s, glucose, hr_max) for s in picked]}


def tool_load(args):
    _, sessions, _ = load()
    hr_max, source = max_heart_rate(sessions)
    if not hr_max:
        return {"avis": "No hi ha freqüència cardíaca per calcular la càrrega."}
    days = daily_load(sessions, hr_max)
    first = min(days)
    today = datetime.now().astimezone().date()
    ctl = atl = 0.0
    rows = []
    day = first
    while day <= today:
        day_load = days.get(day, 0.0)
        form = ctl - atl                      # form uses yesterday's fitness and fatigue
        ctl += (day_load - ctl) / 42
        atl += (day_load - atl) / 7
        rows.append({"dia": day.isoformat(), "carrega": round(day_load), "forma_fisica_ctl": round(ctl, 1),
                     "fatiga_atl": round(atl, 1), "equilibri_tsb": round(form, 1)})
        day += timedelta(days=1)
    return {"metode": "TRIMP de Banister amb la freqüència cardíaca; CTL 42 dies, ATL 7 dies, TSB = CTL − ATL del dia anterior.",
            "fc_maxima": {"valor": hr_max, "origen": source}, "fc_repos": rest_heart()[0], "fc_repos_origen": rest_heart()[1],
            "com_llegir": "Càrrega: l'esforç del dia, que puja amb l'estona i amb la freqüència cardíaca (TRIMP). Forma física (CTL): la càrrega mitjana dels últims 42 dies, el que el cos està acostumat a fer. Fatiga (ATL): la mitjana dels últims 7 dies. Equilibri (TSB): forma física menys fatiga del dia anterior; en negatiu, l'última setmana ha estat més dura que el teu habitual.",
            "avis": "Només compta les sessions que hi ha a Glycosport o als FIT de la carpeta.",
            "salt_de_carrega": dict(load_jump(days, today), com_llegir="Ràtio entre la càrrega dels últims 7 dies i la mitjana setmanal de les 4 setmanes anteriors: 1 és l'habitual."),
            "dies": rows[-int(args.get("dies", 42)):]}


BEFORE = ("preparacio", "recuperacio_min", "hrv_setmanal_ms", "carrega_aguda_dia_abans")   # garmin_abans, in the patterns


def tool_patterns(args):
    _, sessions, glucose = load()
    hr_max, _ = max_heart_rate(sessions)
    rows, missing = [], 0
    for s in sessions:
        if s["minutes"] < int(args.get("minuts_minims", 20)):
            continue
        r = response(s, glucose, hr_max)
        if "glucosa_inici" not in r:
            missing += 1
            continue
        e = r["esforç"]
        hours = max(s["minutes"], 1) / 60
        rows.append({"sessio": s["id"], "esport": r["esport"], "minuts": s["minutes"],
                     "glucosa_inici": r["glucosa_inici"], "canvi_per_hora": r["canvi_per_hora"],
                     "minim": r["glucosa_minima"], "hipoglucemia": bool(r["hipoglucemies"]),
                     "trimp_per_hora": round(e["trimp"] / hours) if e.get("trimp") is not None else None,
                     "fc_mitjana": e.get("fc_mitjana"),
                     "temperatura": (e.get("temperatura_c") or {}).get("mitjana"),
                     "hrv_inicial": (e.get("hrv_rmssd") or {}).get("inicial_ms") or r.get("hrv_glycosport_ms", {}).get("initialHRV"),
                     "hrv_nit_anterior": r.get("hrv_glycosport_ms", {}).get("previousNightHRV"),
                     "ch_g_per_hora": round(r.get("ch_total_g", 0) / hours, 1),
                     **{k: r.get("nit_abans_garmin", {}).get(k) for k in NIGHT if k != "hrv_estat"},
                     **{k: r.get("garmin_abans", {}).get(k) for k in BEFORE}})
    change = [x["canvi_per_hora"] for x in rows]

    def bands(key, limits):
        out = {}
        for label, low, high in limits:
            group = [x for x in rows if x[key] is not None and low <= x[key] < high]
            if group:
                out[label] = {"sessions": len(group), "amb_hipoglucemia": sum(x["hipoglucemia"] for x in group),
                              "canvi_per_hora_mitja": round(sum(x["canvi_per_hora"] for x in group) / len(group))}
        return out

    return {
        "sessions_analitzades": len(rows),
        "sessions_sense_glucosa": missing,
        **({"avis": stale(glucose, max(s["start"] for s in sessions))} if sessions and stale(glucose, max(s["start"] for s in sessions)) else {}),
        "per_glucosa_inicial": bands("glucosa_inici", (("<120", 0, 120), ("120–160", 120, 160), (">160", 160, 999))),
        "per_son_nit_abans": bands("son_hores", (("<6 h", 0, 6), ("6–7 h", 6, 7), ("≥7 h", 7, 99))),
        "per_preparacio": bands("preparacio", (("baixa (<50)", 0, 50), ("moderada (50–74)", 50, 75), ("alta (≥75)", 75, 101))),
        "correlacio_amb_canvi_per_hora": {k: pearson([x[k] for x in rows], change)
                                          for k in ("glucosa_inici", "trimp_per_hora", "fc_mitjana", "temperatura",
                                                    "hrv_inicial", "hrv_nit_anterior", "ch_g_per_hora",
                                                    "son_hores", "son_puntuacio", "hrv_nit_ms", "fc_repos", *BEFORE)},
        "com_llegir": "Correlació de Pearson entre −1 i 1; necessita almenys 5 sessions amb el valor. Negatiu: com més alt el factor, més baixa la glucosa per hora. Amb poques sessions és orientatiu, i els factors es barregen amb l'esport, la durada i la glucosa d'inici de cada sessió. La preparació (Training Readiness), la recuperació i l'HRV setmanal són les de Garmin aquell matí, i la càrrega aguda la del dia abans; surten de l'exportació del compte de Garmin.",
        "sessions": rows,
    }


def tool_daily(args):
    until = date.today()
    since = until - timedelta(days=max(1, min(int(args.get("dies", 14)), 31)) - 1)
    return {"font": "Garmin Connect (clau personal)", "dies": garmin.daily(since, until)}


def tool_metrics(args):
    days = garmin_metrics()
    if not days:
        return {"avis": "No hi ha cap exportació del compte de Garmin a la carpeta dels FIT. Demana-la a garmin.com "
                        "(Compte → Gestió de dades → Exporta les teves dades) i desa-hi el .zip sense descomprimir."}
    until = date.today()
    since = (until - timedelta(days=max(1, min(int(args.get("dies", 30)), 365)) - 1)).isoformat()
    return {"font": "Exportació del compte de Garmin (.zip)", "dades_fins": max(days),
            "com_llegir": "Són números de Garmin, no nostres, i arriben fins al dia de l'exportació: per tenir dies més nous cal "
                          "tornar-la a demanar. Preparació: Training Readiness de 0 a 100, la del matí en despertar-se. "
                          "Recuperació: minuts que Garmin calcula que falten. Càrrega aguda i crònica: la càrrega de Garmin "
                          "de 7 i 28 dies, que no és el TRIMP de carrega_entrenament. Resistència: Endurance Score. "
                          "Curses: temps que Garmin prediu, en segons.",
            "dies": [dict(dia=day, **days[day]) for day in sorted(days) if since <= day <= until.isoformat()]}


def tool_status(args):
    files = []
    for path in export_paths():
        try:
            readings, _, _, exported = read_export(path)
            files.append({"fitxer": path.name, "sessions": len(exported), "lectures_glucosa": len(readings),
                          "glucosa_fins": iso(max(readings)) if readings else None})
        except (OSError, ValueError, KeyError):
            files.append({"fitxer": path.name, "avis": "No s'ha pogut llegir; no compta."})
    path, sessions, glucose = load()
    try:
        garmin.token()
        key = "acceptada per Garmin"
    except RuntimeError:
        key = "no n'hi ha (per desar-la: python3 garmin.py clau)"
    except Exception as error:
        key = garmin_problem(error)
    hr_max, hr_source = max_heart_rate(sessions)
    both = sum(1 for s in sessions if s["fit"] and s["samples"])
    only_fit = sum(1 for s in sessions if s["fit"] and not s["samples"])
    notes = [stale(glucose, max(s["start"] for s in sessions)) if sessions else None, *_garmin_errors.values()]
    metrics = garmin_metrics()
    return {
        "exportacio_garmin": {"dies": len(metrics), "fins": max(metrics)} if metrics else None,
        "exportacions": files,
        "glucosa": {"lectures": len(glucose), "des_de": iso(glucose[0][0]) if glucose else None,
                    "fins": iso(glucose[-1][0]) if glucose else None},
        "sessions": {"total": len(sessions), "glycosport_i_fit": both, "nomes_fit": only_fit,
                     "nomes_glycosport": len(sessions) - both - only_fit,
                     "sense_glucosa": sum(1 for s in sessions if not window(glucose, s["start"], s["end"]) and not nearest(glucose, s["start"]))},
        "garmin": {"clau": key, "ultima_baixada": iso(datetime.fromtimestamp(_synced, timezone.utc)) if _synced else None,
                   "carpeta_fit": os.environ.get("GLYCOSPORT_FIT", str(path.parent))},
        "frequencia_cardiaca": {"maxima": hr_max, "maxima_origen": hr_source,
                                "repos": rest_heart()[0], "repos_origen": rest_heart()[1]},
        "avisos": [n for n in notes if n],
    }


def tool_totals(args):
    _, sessions, glucose = load()
    hr_max, _ = max_heart_rate(sessions)
    per, since = span_of(args, 24)
    groups = {}
    for s in sessions:
        day = s["start"].astimezone().date()
        if day < since:
            continue
        g = groups.setdefault(period(day, per), {"sessions": 0, "hores": 0.0, "km": 0.0, "desnivell_m": 0.0, "carrega": 0.0,
                                                 "amb_glucosa": 0, "amb_hipoglucemia": 0, "esports": {}})
        last = max(s["samples"], key=lambda x: x["_t"], default={})
        summary = s["fit"]["summary"] if s["fit"] else {}
        series = heart_series(s)
        sport = sport_of(s) or "sense esport"
        g["sessions"] += 1
        g["hores"] += s["minutes"] / 60
        g["km"] += (summary.get("distancia_m") or last.get("distance") or 0) / 1000
        g["desnivell_m"] += summary.get("desnivell_m") or last.get("totalAscent") or 0
        g["carrega"] += trimp(series, hr_max, rest_heart_rate()) if series and hr_max else 0
        g["amb_glucosa"] += bool(window(glucose, s["start"], s["end"]) or nearest(glucose, s["start"]))
        g["amb_hipoglucemia"] += bool(lows(window(glucose, s["start"], s["end"] + AFTER)))
        g["esports"][sport] = g["esports"].get(sport, 0) + 1
    return {"per": per,
            "com_llegir": "Sumes de cada període. Càrrega és el TRIMP sumat (només sessions amb freqüència cardíaca). Amb hipoglucèmia: sessions amb glucosa per sota de 70 durant la sessió o l'hora següent. El període en curs és parcial.",
            "periodes": [dict(periode=label, **{k: round(v, 1) if isinstance(v, float) else v for k, v in g.items()})
                         for label, g in sorted(groups.items())]}


def tool_trends(args):
    per, since = span_of(args, 12)
    groups = {}
    for day, row in garmin_range(since, date.today()).items():
        if row:
            groups.setdefault(period(day, per), []).append(row)
    keys = ("son_hores", "son_puntuacio", "hrv_nit_ms", "fc_repos", "estres_mitja", "passos")
    periods = []
    for label, rows in sorted(groups.items()):
        out = {"periode": label, "dies": len(rows)}
        for key in keys:
            values = [r[key] for r in rows if r.get(key) is not None]
            if values:
                out[key] = round(sum(values) / len(values), 1)
        periods.append(out)
    return {"font": "Garmin Connect (clau personal)", "per": per,
            "com_llegir": "Mitjana de cada període; «dies» és quants dies tenen dades de Garmin. El període en curs és parcial.",
            "periodes": periods}


def tool_vo2max(args):
    until = date.today()
    rows = garmin.vo2max(until - timedelta(days=max(1, min(int(args.get("dies", 365)), 365))), until)
    out = {"font": "Garmin Connect (clau personal)", "valors": rows}
    values = [r["vo2max"] for r in rows if r["vo2max"] is not None]
    if len(values) > 1:
        out["canvi"] = round(values[-1] - values[0], 1)
    return out


def tool_today(args):
    today = date.today()
    rows = garmin.daily(today - timedelta(days=30), today)
    out = {"dia": today.isoformat(), "font": "Garmin Connect (clau personal)",
           "com_llegir": "Cada valor d'avui al costat de la mitjana, el mínim i el màxim dels teus últims 30 dies. El son i l'HRV són de la nit passada."}
    for key in ("hrv_nit_ms", "son_hores", "son_puntuacio", "fc_repos"):
        out[key] = baseline(rows, today.isoformat(), key)
    out["hrv_estat"] = next((r.get("hrv_estat") for r in rows if r["dia"] == today.isoformat()), None)
    if out["son_hores"] is None:
        out["avis"] = "Garmin encara no té la nit passada: sincronitza el rellotge."
    try:   # the load needs the sessions; without them the Garmin figures still stand
        loaded = tool_load({"dies": 1})
        out["carrega"] = dict(loaded["dies"][-1], salt_de_carrega=loaded["salt_de_carrega"])
    except Exception:
        pass
    return out


def tool_curve(args):
    _, sessions, _ = load()
    best, count = {}, 0
    # shortcut: every FIT is read again on each call, keep the curves per file if this gets slow
    for s in sessions:
        curve = power_curve(s["fit"]["records"]) if s["fit"] else {}
        count += bool(curve)
        for seconds, watts in curve.items():
            if watts > best.get(seconds, (0, None))[0]:
                best[seconds] = (watts, s["id"])
    if not best:
        return {"avis": "Cap fitxer FIT de la carpeta porta potència."}
    return {"activitats_amb_potencia": count,
            "corba": [{"durada": label, "potencia_w": round(best[seconds][0]), "sessio": best[seconds][1]}
                      for seconds, label in CURVE if seconds in best]}


NOTE = "Només descriptiu: no recomana dosis ni tractament. Glucosa en mg/dL; franja 70–180."
ID = {"type": "object", "required": ["id"], "properties": {"id": {"type": "string", "description": "Id de la sessió (hora d'inici ISO)"}}}
TOOLS = {
    "llista_sessions": (tool_list, "Llista les sessions: les de Glycosport i les activitats dels fitxers FIT de Garmin, amb esport, durada i font. " + NOTE, {
        "type": "object", "properties": {
            "des_de": {"type": "string", "description": "Data ISO mínima, p. ex. 2026-09-01"},
            "fins": {"type": "string", "description": "Data ISO màxima"},
            "limit": {"type": "integer", "description": "Màxim de sessions (per defecte 50)"}}}),
    "resposta_glucosa": (tool_response, "Una sessió: glucosa (inici, final, mínim i quan, ritme de canvi, temps en rang durant i l'hora següent, hipoglucèmies, efecte de cada CH o insulina als 15 i 30 min) i esforç (FC, minuts per zona, TRIMP, temperatura, potència, desacoblament aeròbic, HRV RMSSD i efecte d'entrenament quan hi ha FIT). Amb la clau de Garmin, també la nit abans: hores i puntuació de son, HRV nocturna i FC en repòs. Amb l'exportació del compte de Garmin, també la preparació per entrenar d'aquell matí i la càrrega aguda del dia abans. " + NOTE, ID),
    "sessio": (tool_session, "Tot el detall d'una sessió, amb la corba de glucosa i freqüència cardíaca minut a minut fins una hora després. " + NOTE, ID),
    "compara_sessions": (tool_compare, "Compara glucosa i esforç de diverses sessions (per id o les últimes N). " + NOTE, {
        "type": "object", "properties": {
            "ids": {"type": "array", "items": {"type": "string"}},
            "ultimes": {"type": "integer", "description": "Si no hi ha ids, les últimes N sessions (per defecte 5)"}}}),
    "carrega_entrenament": (tool_load, "Càrrega diària (TRIMP) i la seva evolució: forma física (CTL), fatiga (ATL) i equilibri (TSB), calculades amb la FC de les sessions. " + NOTE, {
        "type": "object", "properties": {"dies": {"type": "integer", "description": "Dies a retornar (per defecte 42)"}}}),
    "patrons": (tool_patterns, "Patrons entre sessions: com canvia la glucosa per hora segons la glucosa d'inici, la intensitat (TRIMP/h), la FC, la temperatura, l'HRV i els CH per hora, i, amb la clau de Garmin, segons el son, l'HRV nocturna i la FC en repòs de la nit abans, i, amb l'exportació del compte de Garmin, segons la preparació per entrenar, la recuperació i l'HRV setmanal d'aquell matí i la càrrega aguda del dia abans; hipoglucèmies per franja de glucosa inicial, per hores de son i per preparació. " + NOTE, {
        "type": "object", "properties": {"minuts_minims": {"type": "integer", "description": "Durada mínima de les sessions (per defecte 20)"}}}),
    "dades_diaries": (tool_daily, "Dades diàries de Garmin Connect (cal la clau personal de Garmin): hores i puntuació de son, son profund i REM, minuts despert, SpO2 de la nit, HRV nocturna i el seu estat, FC en repòs, respiració mitjana, estrès mitjà, Body Battery mínim i màxim, passos i minuts d'intensitat. " + NOTE, {
        "type": "object", "properties": {"dies": {"type": "integer", "description": "Dies fins avui (per defecte 14, màxim 31)"}}}),
    "estat_avui": (tool_today, "Avui respecte dels teus últims 30 dies (cal la clau personal de Garmin): HRV nocturna, hores i puntuació de son i FC en repòs, cadascuna amb la mitjana, el mínim i el màxim propis; i la càrrega d'avui (CTL, ATL, TSB) amb el salt de càrrega de la setmana. " + NOTE, {
        "type": "object", "properties": {}}),
    "vo2max": (tool_vo2max, "Evolució del VO2 màx que calcula Garmin (cal la clau personal de Garmin), un valor per dia en què s'ha actualitzat. " + NOTE, {
        "type": "object", "properties": {"dies": {"type": "integer", "description": "Dies fins avui (per defecte 365, màxim 365)"}}}),
    "totals": (tool_totals, "Totals per mes o per setmana: sessions, hores, quilòmetres, desnivell, càrrega, esports, i quantes sessions tenen glucosa i quantes una hipoglucèmia. " + NOTE, {
        "type": "object", "properties": {
            "per": {"type": "string", "enum": ["mes", "setmana"], "description": "Agrupar per mes (per defecte) o per setmana"},
            "mesos": {"type": "integer", "description": "Mesos enrere (per defecte 6, màxim 24)"}}}),
    "tendencies": (tool_trends, "Tendències de mesos amb les dades diàries de Garmin (cal la clau personal de Garmin): mitjana per mes o per setmana de les hores i la puntuació de son, l'HRV nocturna, la FC en repòs, l'estrès i els passos. " + NOTE, {
        "type": "object", "properties": {
            "per": {"type": "string", "enum": ["mes", "setmana"], "description": "Agrupar per mes (per defecte) o per setmana"},
            "mesos": {"type": "integer", "description": "Mesos enrere (per defecte 6, màxim 12)"}}}),
    "metriques_garmin": (tool_metrics, "Mètriques que només són a l'exportació del compte de Garmin (el .zip que es demana a garmin.com, desat a la carpeta dels FIT), per dia: preparació per entrenar (Training Readiness) i temps de recuperació, càrrega aguda i crònica de Garmin i el seu rati, estat d'entrenament, puntuació de resistència, prediccions de cursa i aclimatació a la calor i l'altitud. " + NOTE, {
        "type": "object", "properties": {"dies": {"type": "integer", "description": "Dies fins avui (per defecte 30, màxim 365)"}}}),
    "estat_dades": (tool_status, "Què ha llegit el servidor i d'on: cada exportació de Glycosport i fins quan té glucosa, quantes sessions tenen FIT o glucosa, si hi ha una exportació del compte de Garmin i fins quin dia, si Garmin accepta la clau i quan s'ha baixat per últim cop, quina FC màxima i en repòs es fa servir, i els avisos pendents. Per quan falta alguna dada. " + NOTE, {
        "type": "object", "properties": {}}),
    "corba_potencia": (tool_curve, "Millor potència mitjana per durada (5 s, 30 s, 1, 5, 20 i 60 min) entre tots els fitxers FIT amb potència, i en quina sessió. " + NOTE, {
        "type": "object", "properties": {}}),
}


# --- MCP over stdio ----------------------------------------------------------

def handle(msg):
    method, params = msg.get("method"), msg.get("params") or {}
    if not isinstance(params, dict):
        params = {}
    if method == "initialize":
        return {"protocolVersion": params.get("protocolVersion", "2025-06-18"),
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "glycosport", "version": "0.8.1"},
                "instructions": "Analitza les sessions de Glycosport i els FIT de Garmin. " + NOTE}
    if method == "ping":
        return {}
    if method == "tools/list":
        # No tool changes anything of the user's; the only thing written is the FIT files it downloads.
        return {"tools": [{"name": n, "description": d, "inputSchema": s, "annotations": {"readOnlyHint": True}}
                          for n, (_, d, s) in TOOLS.items()]}
    if method == "tools/call":
        fn = TOOLS.get(params.get("name"), (None,))[0]
        if not fn:
            raise LookupError(f"Eina desconeguda: {params.get('name')}")
        try:
            text = json.dumps(fn(params.get("arguments") or {}), ensure_ascii=False, indent=1)
            return {"content": [{"type": "text", "text": text}]}
        except Exception as error:  # tool errors go back to the model, not as protocol errors
            return {"content": [{"type": "text", "text": f"Error: {error}"}], "isError": True}
    raise LookupError(f"Method not found: {method}")


def reply_to(line):
    """The answer to one line of input, or None for a notification. Never raises: a bad line
    gets a JSON-RPC error and the server keeps serving."""
    try:
        msg = json.loads(line)
    except json.JSONDecodeError as error:
        return {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": f"Parse error: {error}"}}
    if not isinstance(msg, dict):
        return {"jsonrpc": "2.0", "id": None, "error": {"code": -32600, "message": "Invalid request"}}
    if "id" not in msg:
        return None  # notifications need no answer
    try:
        return {"jsonrpc": "2.0", "id": msg["id"], "result": handle(msg)}
    except LookupError as error:
        return {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": str(error)}}
    except Exception as error:
        return {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32603, "message": f"Internal error: {error}"}}


def main():
    for line in sys.stdin:
        if not line.strip():
            continue
        reply = reply_to(line)
        if reply is not None:
            sys.stdout.write(json.dumps(reply, ensure_ascii=False) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    main()
