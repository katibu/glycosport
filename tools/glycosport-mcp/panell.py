"""A local page with charts of what the MCP reads (no dependencies; the page loads nothing from the network).

    python3 panell.py               writes glycosport-panell.html next to the exports and opens it
    python3 panell.py fitxer.html   writes it there, without opening it

The page is a photo of the moment it is made: run it again after new sessions.
It only describes, like the MCP: no doses, no treatment.
"""
import contextlib
import html
import io
import math
import sys
import webbrowser
from datetime import date, timedelta
from pathlib import Path

import garmin
import server

SPORTS = ("ciclisme", "senderisme", "caminar")   # series 1 to 3, always in this order; any other sport is "altres"
SHAPES = ("cercle", "quadrat", "triangle", "rombe")
MONTHS = "gen. feb. març abr. maig juny jul. ag. set. oct. nov. des.".split()
L, R, T, B = 46, 14, 12, 36   # plot margins
WIDE = 1040                   # charts that take the whole page; the text keeps its size
e = html.escape


def num(value, decimals=0, sign=False):
    value = round(value, decimals) + 0   # adding 0 turns −0.0 into 0
    text = f"{value:{'+' if sign and value else ''}.{decimals}f}".replace(".", ",")
    return text.replace("-", "−")


def day_of(session_id):
    local = server.parse(session_id).astimezone()
    return f"{local.day} {MONTHS[local.month - 1]}"


def ticks(low, high, about=4):
    """Round axis values that cover low..high."""
    if high <= low:
        high = low + 1
    step = 10 ** math.floor(math.log10((high - low) / about))
    step *= next(m for m in (1, 2, 5, 10) if (high - low) / (step * m) <= about + 1)
    first = math.floor(low / step) * step
    return [round(first + step * k, 6) for k in range(round((math.ceil(high / step) * step - first) / step) + 1)]


def axes(domain, yt, width, height, x_marks, x_title="", right=R):
    """The x and y scales, and the recessive grid with its labels."""
    sx = lambda v: L + (v - domain[0]) / ((domain[1] - domain[0]) or 1) * (width - L - right)
    sy = lambda v: height - B - (v - yt[0]) / (yt[-1] - yt[0]) * (height - T - B)
    out = [f'<line class="{"zero" if v == 0 else "rule"}" x1="{L}" x2="{width - right}" y1="{sy(v):.1f}" y2="{sy(v):.1f}"/>'
           f'<text class="tick" x="{L - 6}" y="{sy(v) + 4:.1f}" text-anchor="end">{e(num(v))}</text>' for v in yt]
    out += [f'<text class="tick" x="{sx(v):.1f}" y="{height - B + 15}" text-anchor="middle">{e(text)}</text>' for v, text in x_marks]
    if x_title:
        out.append(f'<text class="tick" x="{(L + width - right) / 2:.1f}" y="{height - 4}" text-anchor="middle">{e(x_title)}</text>')
    return sx, sy, "".join(out)


def svg(body, width, height, label):
    return f'<svg viewBox="0 0 {width} {height}" role="img" aria-label="{e(label)}">{body}</svg>'


def shape(kind, x, y):
    return (f'<circle cx="{x:.1f}" cy="{y:.1f}" r="5.5"/>', f'<rect x="{x - 5:.1f}" y="{y - 5:.1f}" width="10" height="10" rx="1"/>',
            f'<path d="M{x:.1f} {y - 6.5:.1f}l6.5 11.5h-13z"/>', f'<path d="M{x:.1f} {y - 7:.1f}l6.5 7-6.5 7-6.5-7z"/>')[kind]


def kind_of(sport):
    return SPORTS.index(sport) if sport in SPORTS else 3


def bar(x, y, w, h, base, tip):
    """A bar with its data end rounded and its baseline end square (base: 'left', 'right' or 'bottom')."""
    hx, hy, hw, hh = {"left": (x, y, w / 2, h), "right": (x + w / 2, y, w / 2, h), "bottom": (x, y + h / 2, w, h / 2)}[base]
    return (f'<g class="bar" tabindex="0" data-tip="{e(tip)}"><rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" '
            f'rx="{min(4, w / 2, h / 2):.1f}"/><rect x="{hx:.1f}" y="{hy:.1f}" width="{hw:.1f}" height="{hh:.1f}"/></g>')


def scatter(rows, key, title, yt):
    """Glucose change per hour against one factor, one mark per session, coloured and shaped by sport."""
    points = [r for r in rows if r.get(key) is not None]
    if len(points) < 2:
        return ""
    xt = ticks(min(r[key] for r in points), max(r[key] for r in points))
    sx, sy, grid = axes((xt[0], xt[-1]), yt, 520, 280, [(v, num(v)) for v in xt], title)
    marks = ""
    for r in points:
        x, y = sx(r[key]), sy(r["canvi_per_hora"])
        tip = (f"{num(r['canvi_per_hora'], sign=True)} mg/dL per hora\n{day_of(r['sessio'])} · {r['esport']} · {r['minuts']} min\n"
               f"Glucosa d'inici {r['glucosa_inici']} · mínim {r['minim']}"
               + (f"\nPreparació {r['preparacio']}" if r.get("preparacio") is not None else "")
               + (f" · son {num(r['son_hores'], 1)} h" if r.get("son_hores") is not None else ""))
        marks += (f'<g class="pt s{kind_of(r["esport"])}" tabindex="0" data-tip="{e(tip)}">'
                  f'<circle class="hit" cx="{x:.1f}" cy="{y:.1f}" r="12"/>{shape(kind_of(r["esport"]), x, y)}</g>')
    return svg(grid + marks, 520, 280, f"Canvi de glucosa per hora segons {title}: {len(points)} sessions")


def bands(groups):
    """Horizontal bars from zero: the mean change per hour of each band of each factor."""
    rows = [(name, label, g) for name, band in groups for label, g in band.items()]
    if not rows:
        return ""
    xt = ticks(min([g["canvi_per_hora_mitja"] for _, _, g in rows] + [0]), max([g["canvi_per_hora_mitja"] for _, _, g in rows] + [0]))
    left, width, line = 250, WIDE, 28
    height = T + line * len(rows) + 12 * (len(groups) - 1) + B
    sx = lambda v: left + (v - xt[0]) / (xt[-1] - xt[0]) * (width - left - R)
    out = [f'<line class="{"zero" if v == 0 else "rule"}" x1="{sx(v):.1f}" x2="{sx(v):.1f}" y1="{T}" y2="{height - B}"/>'
           f'<text class="tick" x="{sx(v):.1f}" y="{height - B + 15}" text-anchor="middle">{e(num(v))}</text>' for v in xt]
    out.append(f'<text class="tick" x="{(left + width - R) / 2:.1f}" y="{height - 4}" text-anchor="middle">mg/dL per hora, de mitjana</text>')
    y, last = T, rows[0][0]
    for name, label, g in rows:
        y += 12 if name != last else 0
        last, value = name, g["canvi_per_hora_mitja"]
        x0, x1 = sorted((sx(0), sx(value)))
        out.append(f'<text class="label" x="{left - 10}" y="{y + 18}" text-anchor="end">{e(name)} {e(label)} · {g["sessions"]} ses.</text>')
        out.append(bar(x0, y + 6, x1 - x0, 16, "right" if value < 0 else "left",
                       f"{num(value, sign=True)} mg/dL per hora\n{name} {label}\n{g['sessions']} sessions, {g['amb_hipoglucemia']} amb hipoglucèmia"))
        side = 6 if value < 0 else -6   # the figure sits on the empty side of zero
        out.append(f'<text class="value" x="{sx(0) + side:.1f}" y="{y + 18}" text-anchor="{"start" if value < 0 else "end"}">{e(num(value, sign=True))}</text>')
        y += line
    return svg("".join(out), width, height, "Canvi mitjà de glucosa per hora per franges de glucosa d'inici, son i preparació")


def curve(session):
    """One session's glucose minute by minute until an hour after, over the 70–180 range."""
    points = [(p["minut"], p["glucosa"]) for p in session.get("corba") or [] if p.get("glucosa") is not None]
    if len(points) < 2:
        return ""
    yt = ticks(min(40, min(g for _, g in points)), max(300, max(g for _, g in points)))
    xt = ticks(min(0, points[0][0]), points[-1][0])
    sx, sy, grid = axes((xt[0], xt[-1]), yt, 360, 200, [(v, num(v)) for v in xt], "minuts des de l'inici", right=40)
    out = f'<rect class="band" x="{L}" y="{sy(server.HIGH):.1f}" width="{360 - L - 40}" height="{sy(server.LOW) - sy(server.HIGH):.1f}"/>' + grid
    if xt[0] < session["minuts"] < xt[-1]:
        out += (f'<line class="mark" x1="{sx(session["minuts"]):.1f}" x2="{sx(session["minuts"]):.1f}" y1="{T}" y2="{200 - B}"/>'
                f'<text class="tick" x="{sx(session["minuts"]) + 4:.1f}" y="{T + 10}">final</text>')
    out += '<path class="line" d="M' + "L".join(f"{sx(m):.1f} {sy(g):.1f}" for m, g in points) + '"/>'
    out += "".join(f'<circle class="hit" cx="{sx(m):.1f}" cy="{sy(g):.1f}" r="9" data-tip="{e(f"{g} mg/dL{chr(10)}minut {m}")}"/>' for m, g in points)
    m, g = points[-1]
    out += f'<circle class="end" cx="{sx(m):.1f}" cy="{sy(g):.1f}" r="4.5"/><text class="value" x="{sx(m) + 8:.1f}" y="{sy(g) + 4:.1f}">{g}</text>'
    return svg(out, 360, 200, f"Glucosa de la sessió del {day_of(session['sessio'])}: de {points[0][1]} a {g} mg/dL")


def columns(months):
    """Hours of sport a month, one column each."""
    yt = ticks(0, max(hours for _, hours, _ in months))
    sx, sy, grid = axes((-0.5, len(months) - 0.5), yt, WIDE, 240, [(k, MONTHS[m[0].month - 1]) for k, m in enumerate(months)], "hores per mes")
    marks = "".join(bar(sx(k) - 11, sy(hours), 22, sy(0) - sy(hours), "bottom",
                        f"{num(hours, 1)} h\n{MONTHS[first.month - 1]} {first.year}\n{count} sessions")
                    for k, (first, hours, count) in enumerate(months) if hours)
    return svg(grid + marks, WIDE, 240, "Hores d'esport per mes, els últims dotze mesos")


def line(days, values, unit, decimals=0):
    """One figure a day over time: a thin line, broken where a day has no value, with the last one labelled."""
    known = [(d, v) for d, v in zip(days, values) if v is not None]
    if len(known) < 2:
        return ""
    yt = ticks(min(v for _, v in known), max(v for _, v in known))
    sx, sy, grid = axes((days[0].toordinal(), days[-1].toordinal()), yt, WIDE, 170,
                        [(d.toordinal(), MONTHS[d.month - 1]) for d in days if d.day == 1], right=48)
    path, pen = "", "M"
    for d, v in zip(days, values):
        path, pen = (path + f"{pen}{sx(d.toordinal()):.1f} {sy(v):.1f}", "L") if v is not None else (path, "M")
    step = (WIDE - L - 48) / max(len(days) - 1, 1)
    hits = "".join(f'<rect class="hit" x="{sx(d.toordinal()) - step / 2:.1f}" y="{T}" width="{step:.1f}" height="{170 - T - B}" '
                   f'data-tip="{e(f"{num(v, decimals)} {unit}{chr(10)}{d.day} {MONTHS[d.month - 1]}")}"/>' for d, v in known)
    d, v = known[-1]
    end = (f'<circle class="end" cx="{sx(d.toordinal()):.1f}" cy="{sy(v):.1f}" r="4.5"/>'
           f'<text class="value" x="{sx(d.toordinal()) + 8:.1f}" y="{sy(v) + 4:.1f}">{e(num(v, decimals))}</text>')
    return svg(f'{grid}<path class="line" d="{path}"/>{hits}{end}', WIDE, 170, f"Evolució diària, últim valor {num(v, decimals)} {unit}")


STYLE = """
:root { --page: #f4f3ee; --surface: #fcfcfb; --ink: #0b0b0b; --ink2: #52514e; --muted: #898781; --grid: #e1e0d9; --axis: #c3c2b7;
  --border: rgba(11,11,11,.1); --band: rgba(11,11,11,.06); --s0: #2a78d6; --s1: #eb6834; --s2: #1baf7a; --s3: #898781; }
@media (prefers-color-scheme: dark) { :root { --page: #121211; --surface: #1a1a19; --ink: #f0efec; --ink2: #c3c2b7; --grid: #2c2c2a;
  --axis: #383835; --border: rgba(255,255,255,.1); --band: rgba(255,255,255,.07); --s0: #3987e5; --s1: #d95926; --s2: #199e70; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--page); color: var(--ink); font: 15px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; font-variant-numeric: tabular-nums; }
main { max-width: 1120px; margin: 0 auto; padding: 28px 16px 48px; }
h1 { font-size: 24px; font-weight: 600; margin: 0; } h2 { font-size: 17px; font-weight: 600; margin: 0 0 2px; } h3 { font-size: 14px; font-weight: 600; margin: 0; }
p { margin: 0; color: var(--ink2); } .sub { font-size: 13px; margin-bottom: 12px; } .note { margin-top: 10px; font-size: 13px; }
section, .tile { background: var(--surface); border: 1px solid var(--border); border-radius: 12px; padding: 18px 20px; margin-top: 16px; }
.grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 16px; }
.tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap: 12px; margin-top: 16px; }
.tile { margin: 0; padding: 14px 16px; } .tile b { display: block; font-size: 26px; font-weight: 600; line-height: 1.2; }
.legend { display: flex; flex-wrap: wrap; gap: 16px; font-size: 13px; color: var(--ink2); margin-bottom: 8px; }
.legend span { display: inline-flex; align-items: center; gap: 6px; } .legend svg { width: 16px; height: 16px; }
svg { display: block; width: 100%; height: auto; overflow: visible; }
.rule { stroke: var(--grid); stroke-width: 1; } .zero { stroke: var(--axis); stroke-width: 1.5; } .mark { stroke: var(--axis); stroke-dasharray: 3 3; }
.tick { fill: var(--muted); font-size: 11px; } .label { fill: var(--ink2); font-size: 12px; } .value { fill: var(--ink); font-size: 12px; font-weight: 600; }
.band { fill: var(--band); } .line { fill: none; stroke: var(--s0); stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; }
.end { fill: var(--s0); stroke: var(--surface); stroke-width: 2; } .hit { fill: transparent; stroke: none; }
.pt > :not(.hit) { stroke: var(--surface); stroke-width: 2; } .s0 { fill: var(--s0); } .s1 { fill: var(--s1); } .s2 { fill: var(--s2); } .s3 { fill: var(--s3); }
.bar rect { fill: var(--s0); } .pt:hover > :not(.hit), .pt:focus > :not(.hit), .bar:hover rect, .bar:focus rect { filter: brightness(1.2); }
.pt, .bar { outline: none; } .pt:focus-visible .hit, .bar:focus-visible rect { stroke: var(--ink); stroke-width: 1.5; }
.scroll { overflow-x: auto; } .scroll svg { min-width: 640px; }   /* wide charts scroll on a narrow screen instead of shrinking */ table { border-collapse: collapse; width: 100%; font-size: 13px; }
th, td { padding: 6px 10px; text-align: right; border-bottom: 1px solid var(--border); white-space: nowrap; }
th { color: var(--ink2); font-weight: 600; } th:nth-child(-n+2), td:nth-child(-n+2) { text-align: left; }
#tip { position: fixed; z-index: 9; pointer-events: none; white-space: pre-line; background: var(--ink); color: var(--surface);
  font-size: 12px; line-height: 1.45; padding: 7px 10px; border-radius: 8px; max-width: 260px; }
#tip::first-line { font-weight: 600; font-size: 13px; }
footer { margin-top: 20px; font-size: 13px; color: var(--muted); }
"""
SCRIPT = """
const tip = document.getElementById('tip');
function show(el, x, y) {
  tip.textContent = el.dataset.tip; tip.hidden = false;
  tip.style.left = Math.max(8, Math.min(x, innerWidth - tip.offsetWidth - 8)) + 'px';
  tip.style.top = (y + tip.offsetHeight + 8 > innerHeight ? y - tip.offsetHeight - 24 : y) + 'px';
}
addEventListener('pointermove', ev => { const el = ev.target.closest('[data-tip]'); if (el) show(el, ev.clientX + 14, ev.clientY + 14); else tip.hidden = true; });
addEventListener('focusin', ev => { const el = ev.target.closest('[data-tip]'); if (el) { const b = el.getBoundingClientRect(); show(el, b.left, b.bottom + 6); } });
addEventListener('focusout', () => { tip.hidden = true; });
"""


def page():
    """The whole page as text, from what the MCP's tools return."""
    today = date.today()
    days = [today - timedelta(days=k) for k in range(89, -1, -1)]
    try:
        nights = server.garmin_range(days[0], today)   # before the patterns, which ask for the same nights
    except Exception:   # no key, or Garmin not answering: the page goes without the sleep and HRV lines
        nights = {}
    patterns, status, metrics = server.tool_patterns({}), server.tool_status({}), server.garmin_metrics()
    rows = patterns["sessions"]
    kinds = sorted({kind_of(r["esport"]) for r in rows})
    legend = "".join(f'<span><svg viewBox="0 0 16 16" aria-hidden="true"><g class="pt s{k}">{shape(k, 8, 8)}</g></svg>'
                     f'{e((SPORTS + ("altres esports",))[k].capitalize())} ({sum(kind_of(r["esport"]) == k for r in rows)}), {SHAPES[k]}</span>' for k in kinds)
    yt = ticks(min([r["canvi_per_hora"] for r in rows] + [0]), max([r["canvi_per_hora"] for r in rows] + [0]))
    glucose_until = server.parse(status["glucosa"]["fins"]).astimezone() if status["glucosa"]["fins"] else None
    export = status.get("exportacio_garmin")
    tiles = [(len(rows), "sessions amb glucosa"), (sum(r["hipoglucemia"] for r in rows), "amb hipoglucèmia (<70)"),
             (f"{glucose_until.day} {MONTHS[glucose_until.month - 1]}" if glucose_until else "—", "glucosa fins al"),
             (day_of(export["fins"] + "T12:00:00Z") if export else "—", "exportació de Garmin fins al")]
    sections = [f'<div class="tiles">{"".join(f"<div class=tile><b>{e(str(value))}</b><p>{e(label)}</p></div>" for value, label in tiles)}</div>']
    sections += [f'<section><p class="note">{e(note)}</p></section>' for note in status["avisos"]]

    charts = [scatter(rows, key, title, yt) for key, title in (
        ("glucosa_inici", "glucosa d'inici (mg/dL)"), ("preparacio", "preparació de Garmin aquell matí (0–100)"))]
    if any(charts):
        sections.append(
            '<section><h2>Què fa la glucosa durant la sessió</h2><p class="sub">Canvi en mg/dL per hora de cada sessió de 20 minuts o més. '
            f'Per sota de zero, baixa.</p><div class="legend">{legend}</div><div class="grid">{"".join(f"<div>{c}</div>" for c in charts if c)}</div>'
            '<p class="note">Amb poques sessions és orientatiu: aquests factors es barregen amb l\'esport, la durada i la glucosa d\'inici.</p></section>')
    chart = bands([(name, patterns[key]) for name, key in (("Glucosa d'inici", "per_glucosa_inicial"), ("Son", "per_son_nit_abans"),
                                                          ("Preparació", "per_preparacio")) if patterns.get(key)])
    if chart:
        sections.append(f'<section><h2>Canvi mitjà per franges</h2><p class="sub">Mitjana del canvi per hora de les sessions de cada franja.</p><div class="scroll">{chart}</div></section>')

    recent = []
    for r in rows[:6]:
        drawn = curve(server.tool_session({"id": r["sessio"]}))
        if drawn:
            recent.append(f'<div><h3>{e(day_of(r["sessio"]))} · {e(str(r["esport"]))}</h3><p class="sub">{r["minuts"]} min · inici {r["glucosa_inici"]} · '
                          f'mínim {r["minim"]} mg/dL</p>{drawn}</div>')
    if recent:
        sections.append('<section><h2>Les últimes sessions</h2><p class="sub">Glucosa des de l\'inici fins una hora després del final. '
                        f'La franja grisa és el rang de {server.LOW} a {server.HIGH} mg/dL.</p><div class="grid">{"".join(recent)}</div></section>')

    totals = {p["periode"]: p for p in server.tool_totals({"mesos": 12})["periodes"]}
    firsts = sorted({d.replace(day=1) for d in (today - timedelta(days=k) for k in range(0, 365, 15))})[-12:]
    months = [(f, totals.get(f"{f:%Y-%m}", {}).get("hores", 0), totals.get(f"{f:%Y-%m}", {}).get("sessions", 0)) for f in firsts]
    if any(hours for _, hours, _ in months):
        sections.append(f'<section><h2>Hores d\'esport per mes</h2><p class="sub">Totes les sessions, amb glucosa o sense.</p><div class="scroll">{columns(months)}</div></section>')

    daily = [(title, line(days, values, unit, decimals)) for title, values, unit, decimals in (
        ("Preparació per entrenar, al matí (0–100)", [metrics.get(str(d), {}).get("preparacio") for d in days], "de 100", 0),
        ("Hores de son", [nights.get(d, {}).get("son_hores") for d in days], "h", 1),
        ("HRV de la nit (ms)", [nights.get(d, {}).get("hrv_nit_ms") for d in days], "ms", 0))]
    if any(chart for _, chart in daily):
        sections.append('<section><h2>Els últims 90 dies</h2><p class="sub">Dades de Garmin, un valor per dia.</p>'
                        + "".join(f'<h3>{e(title)}</h3><div class="scroll">{chart}</div>' for title, chart in daily if chart) + "</section>")

    cell = lambda value, decimals=0: "—" if value is None else e(num(value, decimals))
    table = "".join(f'<tr><td>{e(day_of(r["sessio"]))}</td><td>{e(str(r["esport"]))}</td><td>{r["minuts"]}</td><td>{cell(r["glucosa_inici"])}</td>'
                    f'<td>{e(num(r["canvi_per_hora"], sign=True))}</td><td>{cell(r["minim"])}</td><td>{"sí" if r["hipoglucemia"] else "no"}</td>'
                    f'<td>{cell(r.get("son_hores"), 1)}</td><td>{cell(r.get("preparacio"))}</td></tr>' for r in rows)
    sections.append('<section><h2>Les sessions, en taula</h2><div class="scroll"><table><thead><tr><th>Dia</th><th>Esport</th><th>Minuts</th>'
                    "<th>Glucosa d'inici</th><th>Canvi per hora</th><th>Mínim</th><th>Hipoglucèmia</th><th>Son (h)</th><th>Preparació</th></tr></thead>"
                    f"<tbody>{table}</tbody></table></div></section>")
    return ('<!doctype html><html lang="ca"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">'
            f"<title>Glycosport · panell</title><style>{STYLE}</style></head><body><main><h1>Glycosport</h1>"
            f'<p>Panell fet el {today.day} {MONTHS[today.month - 1]} {today.year}. És una foto: torna a executar <code>python3 panell.py</code> per posar-lo al dia.</p>'
            + "".join(sections) +
            "<footer>Només descriptiu: no recomana dosis ni tractament. Glucosa en mg/dL. Les dades no surten d'aquest ordinador.</footer>"
            f'</main><div id="tip" hidden></div><script>{SCRIPT}</script></body></html>')


if __name__ == "__main__":
    target = Path(sys.argv[1]).expanduser() if len(sys.argv) > 1 else garmin.folder() / "glycosport-panell.html"
    try:
        with contextlib.redirect_stderr(io.StringIO()):   # the Garmin download lists its files there; its errors show on the page
            text = page()
        target.write_text(text, encoding="utf-8")
    except (RuntimeError, OSError, ValueError) as error:   # ValueError: no export that can be read
        sys.exit(str(error))
    print(f"Panell desat a {target}")
    if len(sys.argv) == 1:
        webbrowser.open(target.as_uri())
