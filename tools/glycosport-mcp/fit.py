"""Minimal reader of Garmin FIT activity files (no dependencies).

Port of the app's FitImport.swift, extended to the per-second `record` fields.
Reads `session` (18), `record` (20) and `hrv` (78); everything else is skipped.
Accepts .fit files and .zip archives (Garmin Connect "Export original").
"""
import io
import zipfile
from datetime import datetime, timedelta, timezone

EPOCH = datetime(1989, 12, 31, tzinfo=timezone.utc)

# base type (low 5 bits) -> (bytes, signed, invalid value)
BASE = {0x00: (1, False, 0xFF), 0x01: (1, True, 0x7F), 0x02: (1, False, 0xFF), 0x0A: (1, False, 0x00),
        0x0D: (1, False, 0xFF), 0x03: (2, True, 0x7FFF), 0x04: (2, False, 0xFFFF), 0x0B: (2, False, 0x0000),
        0x05: (4, True, 0x7FFFFFFF), 0x06: (4, False, 0xFFFFFFFF), 0x0C: (4, False, 0x00000000)}

# record field -> (name, scale, offset)
RECORD = {3: ("fc", 1, 0), 4: ("cadencia", 1, 0), 5: ("distancia_m", 100, 0), 6: ("velocitat_ms", 1000, 0),
          7: ("potencia", 1, 0), 13: ("temperatura", 1, 0), 2: ("altitud", 5, 500),
          73: ("velocitat_ms", 1000, 0), 78: ("altitud", 5, 500)}
SESSION = {5: "sport", 6: "subsport", 7: "temps_s", 9: "distancia_m", 22: "desnivell_m", 11: "calories",
           16: "fc_mitjana", 17: "fc_maxima", 24: "efecte_aerobic", 137: "efecte_anaerobic"}


class FitError(ValueError):
    pass


def fit_files(data):
    """The .fit payloads in a file: itself, or every .fit inside a zip."""
    if data[:4] == b"PK\x03\x04":
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            return [archive.read(n) for n in archive.namelist() if n.lower().endswith(".fit")]
    return [data]


def _first(values, number):
    items = values.get(number) or []
    return items[0] if items and items[0] is not None else None


def read(data):
    """Parse one FIT payload into {start, records[], rr[], summary{}}."""
    state = {"session": {}, "records": [], "rr": [], "last_ts": None}

    def message(global_number, values):
        ts = _first(values, 253)
        if ts is not None:
            state["last_ts"] = ts
        if global_number == 20 and ts is not None:
            row = {"t": EPOCH + timedelta(seconds=ts)}
            for number, (name, scale, offset) in RECORD.items():
                value = _first(values, number)
                if value is not None:
                    row[name] = value / scale - offset
            state["records"].append(row)
        elif global_number == 78:
            state["rr"] += [v for v in (values.get(0) or []) if v is not None]
        elif global_number == 18:
            start = _first(values, 2)
            if start is not None:
                state["session"]["start"] = EPOCH + timedelta(seconds=start)
            for number, name in SESSION.items():
                value = _first(values, number)
                if value is not None:
                    scale = {7: 1000, 9: 100, 24: 10, 137: 10}.get(number, 1)
                    state["session"][name] = value / scale

    _walk(data, message, state)
    session = state["session"]
    if "start" not in session and state["records"]:
        session["start"] = state["records"][0]["t"]
    if "start" not in session:
        raise FitError("el FIT no té hora d'inici")
    return {"start": session.pop("start"), "summary": session, "records": state["records"], "rr": state["rr"]}


def _walk(data, message, state):
    if len(data) < 14 or data[8:12] != b".FIT":
        raise FitError("no és un fitxer FIT")
    header_size = data[0]
    end = header_size + int.from_bytes(data[4:8], "little")
    if len(data) < end:
        raise FitError("fitxer FIT incomplet")
    definitions = {}
    i = header_size

    def values_of(definition):
        nonlocal i
        values = {}
        order = "big" if definition["big"] else "little"
        for number, size, base in definition["fields"]:
            raw = data[i:i + size]
            i += size
            width, signed, bad = BASE.get(base & 0x1F, (0, False, 0))
            if not width or size % width:
                continue
            items = []
            for k in range(0, size, width):
                chunk = raw[k:k + width]
                items.append(None if int.from_bytes(chunk, order) == bad
                             else int.from_bytes(chunk, order, signed=signed))
            values[number] = items
        i += definition["dev"]
        return values

    while i < end:
        header = data[i]
        i += 1
        if header & 0x80:  # compressed timestamp header, local types 0-3
            definition = definitions.get((header >> 5) & 0x03)
            if definition is None:
                raise FitError("missatge sense definició")
            values = values_of(definition)
            last = state["last_ts"]
            if last is not None and 253 not in values:
                offset = header & 0x1F
                ts = (last & ~0x1F) + offset + (0x20 if offset < (last & 0x1F) else 0)
                values[253] = [ts]
            message(definition["global"], values)
        elif header & 0x40:  # definition message
            big = data[i + 1] == 1
            global_number = int.from_bytes(data[i + 2:i + 4], "big" if big else "little")
            count = data[i + 4]
            i += 5
            fields = [(data[i + 3 * k], data[i + 3 * k + 1], data[i + 3 * k + 2]) for k in range(count)]
            i += 3 * count
            dev = 0
            if header & 0x20:
                dev_count = data[i]
                i += 1
                dev = sum(data[i + 3 * k + 1] for k in range(dev_count))
                i += 3 * dev_count
            definitions[header & 0x0F] = {"global": global_number, "big": big, "fields": fields, "dev": dev}
        else:
            definition = definitions.get(header & 0x0F)
            if definition is None:
                raise FitError("missatge sense definició")
            message(definition["global"], values_of(definition))


# --- HRV (same rules as the app's HRVCalculator) ------------------------------

WINDOW_MS = 5 * 60 * 1000
MIN_BEATS = 20


def clean(rr):
    out = []
    for value in rr:
        if 300 <= value <= 2000 and not (out and abs(value - out[-1]) > out[-1] * 0.2):
            out.append(value)
    return out


def rmssd(rr):
    if len(rr) < 2:
        return None
    squares = [(b - a) ** 2 for a, b in zip(rr, rr[1:])]
    return (sum(squares) / len(squares)) ** 0.5


def hrv(raw):
    rr = clean(raw)
    if len(rr) < MIN_BEATS:
        return None
    windows, elapsed = [[]], 0.0
    for value in rr:
        if elapsed >= WINDOW_MS * len(windows):
            windows.append([])
        windows[-1].append(value)
        elapsed += value
    usable = [rmssd(w) for w in windows if len(w) >= MIN_BEATS]
    tail, tail_time = [], 0.0
    for value in reversed(rr):
        if tail_time >= WINDOW_MS:
            break
        tail.insert(0, value)
        tail_time += value
    r = lambda x: round(x, 1) if x is not None else None
    return {"inicial_ms": r(rmssd(windows[0]) if len(windows[0]) >= MIN_BEATS else None),
            "final_ms": r(rmssd(tail) if len(tail) >= MIN_BEATS else None),
            "mitjana_ms": r(sum(usable) / len(usable) if usable else None),
            "batecs": len(rr)}
