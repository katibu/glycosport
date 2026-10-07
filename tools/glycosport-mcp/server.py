#!/usr/bin/env python3
"""Glycosport MCP server: glucose analysis of exported sport sessions.

Reads the JSON that Glycosport exports (Settings → Export sessions → full JSON)
and answers descriptive questions about how glucose responded to each session.
It never suggests doses or treatment.

No dependencies: plain Python 3.9+, MCP over stdio (newline-delimited JSON-RPC).
Set GLYCOSPORT_EXPORT to a .json export or to a folder; in a folder the newest
glycosport-sessions*.json is used.
"""
import json
import os
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

LOW, HIGH = 70, 180
AFTER = timedelta(hours=1)
SPORTS = {0: "genèric", 1: "córrer", 2: "ciclisme", 5: "natació", 10: "entrenament", 11: "caminar",
          15: "rem", 17: "senderisme", 21: "esquí de fons", 41: "kayak", 53: "trail"}


def parse(ts):
    return datetime.fromisoformat(ts.replace("Z", "+00:00"))


def iso(dt):
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


# --- Data ------------------------------------------------------------------

def export_path():
    raw = os.environ.get("GLYCOSPORT_EXPORT", "~/Downloads")
    path = Path(raw).expanduser()
    if path.is_dir():
        files = sorted(path.glob("glycosport-sessions*.json"), key=lambda p: p.stat().st_mtime)
        if not files:
            raise FileNotFoundError(f"No glycosport-sessions*.json in {path}")
        return files[-1]
    return path


def load():
    path = export_path()
    data = json.loads(path.read_text())
    glucose = sorted(((parse(g["timestamp"]), g["glucose"]) for g in data.get("glucoseSamples", [])),
                     key=lambda g: g[0])
    samples = [dict(s, _t=parse(s["timestamp"]), _start=parse(s["startTimestamp"]) if s.get("startTimestamp") else None)
               for s in data.get("activitySamples", [])]
    events = [dict(e, _t=parse(e["timestamp"]), _start=parse(e["sessionStart"])) for e in data.get("interventions", [])]
    sessions = []
    for s in data.get("sessions", []):
        start = parse(s["startedAt"])
        end = parse(s["endedAt"]) if s.get("endedAt") else start + timedelta(minutes=s.get("durationMinutes", 0))
        own = [x for x in samples if x["_start"] and abs((x["_start"] - start).total_seconds()) < 120]
        sessions.append({
            "id": iso(start), "name": s.get("name", ""), "start": start, "end": end,
            "minutes": s.get("durationMinutes") or round((end - start).total_seconds() / 60),
            "samples": own,
            "events": sorted((e for e in events if abs((e["_start"] - start).total_seconds()) < 120), key=lambda e: e["_t"]),
            "hrv": {k: s[k] for k in ("previousNightHRV", "initialHRV", "finalHRV", "averageHRV") if s.get(k) is not None},
        })
    sessions.sort(key=lambda s: s["start"], reverse=True)
    return path, sessions, glucose


# --- Analysis --------------------------------------------------------------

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


def activity(session):
    s = session["samples"]
    if not s:
        return {}
    last = max(s, key=lambda x: x["_t"])
    hr = [x["heartRate"] for x in s if x.get("heartRate")]
    out = {"esport": SPORTS.get(last.get("sport"), f"codi {last.get('sport')}")}
    if hr:
        out["fc_mitjana"] = round(sum(hr) / len(hr))
        out["fc_maxima"] = max(hr)
    if (last.get("distance") or 0) >= 50:
        out["distancia_km"] = round(last["distance"] / 1000, 2)
    if last.get("totalAscent"):
        out["desnivell_positiu_m"] = round(last["totalAscent"])
    return out


def response(session, glucose):
    start, end = session["start"], session["end"]
    during = window(glucose, start, end)
    after = window(glucose, end, end + AFTER)
    first = nearest(glucose, start)
    out = {"sessio": session["id"], "nom": session["name"], "minuts": session["minutes"], **activity(session)}
    if not during:
        out["avis"] = "No hi ha glucosa registrada durant aquesta sessió."
        return out
    if first and first not in during:
        during = [first] + during  # the reading in force when the session started
    low_t, low_g = min(during, key=lambda p: p[1])
    start_g = during[0][1]
    end_g = during[-1][1]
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
        events.append({"tipus": "CH" if e["kind"] == "carbohydrates" else "insulina",
                       "quantitat": e["amount"], "unitat": "g" if e["kind"] == "carbohydrates" else "U",
                       "minut": round((e["_t"] - start).total_seconds() / 60),
                       "glucosa": at[1] if at else None,
                       "glucosa_15_min": later[15][1] if later[15] else None,
                       "glucosa_30_min": later[30][1] if later[30] else None})
    if events:
        out["anotacions"] = events
        out["ch_total_g"] = sum(e["quantitat"] for e in events if e["tipus"] == "CH")
    if session["hrv"]:
        out["hrv_ms"] = session["hrv"]
    return out


def find(sessions, ident):
    for s in sessions:
        if s["id"] == ident:
            return s
    target = parse(ident)
    match = min(sessions, key=lambda s: abs(s["start"] - target), default=None)
    if match and abs(match["start"] - target) <= timedelta(minutes=5):
        return match
    raise ValueError(f"No hi ha cap sessió que comenci a {ident}. Fes servir llista_sessions per veure els identificadors.")


# --- Tools -----------------------------------------------------------------

def tool_list(args):
    path, sessions, _ = load()
    since = parse(args["des_de"]) if args.get("des_de") else None
    until = parse(args["fins"]) if args.get("fins") else None
    rows = [{"id": s["id"], "nom": s["name"], "minuts": s["minutes"], **activity(s), "anotacions": len(s["events"])}
            for s in sessions
            if (not since or s["start"] >= since) and (not until or s["start"] <= until)]
    return {"fitxer": str(path), "sessions": rows[: int(args.get("limit", 50))]}


def tool_session(args):
    _, sessions, glucose = load()
    s = find(sessions, args["id"])
    out = response(s, glucose)
    series = window(glucose, s["start"], s["end"] + AFTER)
    out["corba"] = [{"minut": round((t - s["start"]).total_seconds() / 60), "glucosa": g} for t, g in series]
    return out


def tool_response(args):
    _, sessions, glucose = load()
    return response(find(sessions, args["id"]), glucose)


def tool_compare(args):
    _, sessions, glucose = load()
    picked = [find(sessions, i) for i in args["ids"]] if args.get("ids") else sessions[: int(args.get("ultimes", 5))]
    return {"sessions": [response(s, glucose) for s in picked]}


NOTE = "Només descriptiu: no recomana dosis ni tractament. Glucosa en mg/dL; franja 70–180."
TOOLS = {
    "llista_sessions": (tool_list, "Llista les sessions d'esport exportades de Glycosport (id, nom, durada, esport, FC, distància). " + NOTE, {
        "type": "object", "properties": {
            "des_de": {"type": "string", "description": "Data ISO mínima, p. ex. 2026-09-01"},
            "fins": {"type": "string", "description": "Data ISO màxima"},
            "limit": {"type": "integer", "description": "Màxim de sessions (per defecte 50)"}}}),
    "resposta_glucosa": (tool_response, "Com ha respost la glucosa en una sessió: inici, final, mínim i quan, ritme de canvi fins al mínim (mg/dL per minut), temps en rang durant i l'hora següent, hipoglucèmies i efecte de cada CH o insulina als 15 i 30 min. " + NOTE, {
        "type": "object", "required": ["id"], "properties": {"id": {"type": "string", "description": "Id de la sessió (hora d'inici ISO)"}}}),
    "sessio": (tool_session, "Tot el detall d'una sessió: la resposta de glucosa i la corba minut a minut fins una hora després. " + NOTE, {
        "type": "object", "required": ["id"], "properties": {"id": {"type": "string", "description": "Id de la sessió (hora d'inici ISO)"}}}),
    "compara_sessions": (tool_compare, "Compara la resposta de glucosa de diverses sessions (per id o les últimes N). " + NOTE, {
        "type": "object", "properties": {
            "ids": {"type": "array", "items": {"type": "string"}},
            "ultimes": {"type": "integer", "description": "Si no hi ha ids, les últimes N sessions (per defecte 5)"}}}),
}


# --- MCP over stdio ----------------------------------------------------------

def handle(msg):
    method, params = msg.get("method"), msg.get("params") or {}
    if method == "initialize":
        return {"protocolVersion": params.get("protocolVersion", "2025-06-18"),
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "glycosport", "version": "0.1.0"},
                "instructions": "Analitza les sessions exportades de Glycosport. " + NOTE}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [{"name": n, "description": d, "inputSchema": s} for n, (_, d, s) in TOOLS.items()]}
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


def main():
    for line in sys.stdin:
        if not line.strip():
            continue
        msg = json.loads(line)
        if "id" not in msg:
            continue  # notifications need no answer
        try:
            reply = {"jsonrpc": "2.0", "id": msg["id"], "result": handle(msg)}
        except LookupError as error:
            reply = {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": str(error)}}
        sys.stdout.write(json.dumps(reply, ensure_ascii=False) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
