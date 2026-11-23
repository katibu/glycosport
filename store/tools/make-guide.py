#!/usr/bin/env python3
"""Builds the Glycosport website in web/: one page per language (ca.html, es.html, en.html), and index.html.

One layout, three texts. Every translatable piece is written once as (ca, es, en)
and rendered as three sibling elements; the page shows the chosen language.
Run from the repository root: python3 store/tools/make-guide.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[2]
WEB = ROOT / "web"
LOGO = re.search(r'url\("data:image/png;base64,[^"]+"\)', (WEB / "privacy-policy.html").read_text()).group(0)


def t(ca, es, en, tag="span", cls=""):
    extra = f" {cls}" if cls else ""
    return "".join(
        f'<{tag} class="l l-{code}{extra}" lang="{code}">{text}</{tag}>'
        for code, text in (("ca", ca), ("es", es), ("en", en))
    )


WATCHES = [
    ("Enduro", ["Enduro 3"]),
    ("fēnix", ["fēnix 7 / 7S / 7X", "fēnix 7 Pro / 7S Pro / 7X Pro", "fēnix 8 (43/47 mm)", "fēnix 8 Pro 47 mm",
               "fēnix 8 Solar (47/51 mm)", "fēnix 9 (43/47 mm)", "fēnix 9 Pro (43/47/51 mm)",
               "fēnix 9 Pro Solar (47/51 mm)", "fēnix E"]),
    ("epix", ["epix Pro (42/47/51 mm)"]),
    ("Forerunner", ["Forerunner 255 / 255S", "Forerunner 255 Music / 255S Music", "Forerunner 265 / 265S",
                    "Forerunner 955", "Forerunner 965", "Forerunner 970"]),
    ("Instinct", ["Instinct 3 AMOLED (45/50 mm)"]),
    ("Venu", ["Venu 3 / 3S"]),
]


# Bike computers: the Data Field only (an Edge has no Glance).
EDGES = [
    ("Edge 500", ["Edge 530", "Edge 540 / 540 Solar", "Edge 550"]),
    ("Edge 800", ["Edge 830", "Edge 840 / 840 Solar", "Edge 850"]),
    ("Edge 1000", ["Edge 1030", "Edge 1030 Bontrager", "Edge 1030 Plus", "Edge 1040 / 1040 Solar", "Edge 1050", "Edge 1060"]),
    ("Edge Explore, MTB", ["Edge Explore 2", "Edge MTB"]),
]


def watch_list(groups=WATCHES):
    rows = []
    for family, models in groups:
        items = "".join(f"<li>{m}</li>" for m in models)
        rows.append(f'<div class="family"><h4>{family}</h4><ul>{items}</ul></div>')
    return "".join(rows)


# Store pages. The guide is published once the apps are public; until these are set,
# the download buttons render without a link and the build prints a warning.
STORES = {
    "apple": "https://apps.apple.com/app/id6817328267",    # App Store page of the iPhone app
    "google": "https://play.google.com/store/apps/details?id=com.katibu.glycosport",   # Google Play page of the Android app
    "garmin": "https://apps.garmin.com/apps/add1f749-4db7-46ca-8d2a-78a7886d686a",   # Connect IQ store page of the Glance
}
# The Data Field has its own store page; the setup step links both.
# Store pages open in their own tab, the guide stays open; screen readers hear it from #new-tab-note.
NEW_TAB = 'target="_blank" rel="noopener" aria-describedby="new-tab-note"'


def store_link(href, text):
    return f'<a href="{href}" {NEW_TAB}>{text}</a>' if href else text


GLANCE_LINK = store_link(STORES["garmin"], "Glance")
DATAFIELD_LINK = store_link("https://apps.garmin.com/apps/1002fcd5-1165-4dee-a6b4-d09109d43e53", "Data Field")
APPSTORE_LINK = store_link(STORES["apple"], "App Store")
PLAY_LINK = store_link(STORES["google"], "Google Play")
missing = [k for k, v in STORES.items() if not v]
if missing:
    print("NOT READY TO PUBLISH: store links missing (" + ", ".join(missing) + "); buttons show as coming soon.")


def store_button(key, label, hint, glyph):
    href = STORES[key]
    inner = f'{msym(glyph)}<span><small>{hint}</small>{label}</span>'
    if href:
        return f'<a class="store" href="{href}" {NEW_TAB}>{inner}</a>'
    soon = t("aviat", "pronto", "soon", "span", "soon-tag")
    return f'<span class="store soon">{inner}{soon}</span>'


# Icons: Phosphor, regular weight (MIT, @phosphor-icons/core 2.1.1), 256-unit viewBox, filled with currentColor.
NO_CLOSE = '<path d="M213.92,210.62l-160-176A8,8,0,1,0,42.08,45.38L56,60.69V216a24,24,0,0,0,24,24h96a24,24,0,0,0,23.82-21.11l2.26,2.49a8,8,0,1,0,11.84-10.76ZM184,216a8,8,0,0,1-8,8H80a8,8,0,0,1-8-8V78.29l112,123.2ZM68.7,24a8,8,0,0,1,8-8H176a24,24,0,0,1,24,24V150.83a8,8,0,1,1-16,0V40a8,8,0,0,0-8-8H76.7A8,8,0,0,1,68.7,24Z"/>'
BACK = '<path d="M168.49,199.51a12,12,0,0,1-17,17l-80-80a12,12,0,0,1,0-17l80-80a12,12,0,0,1,17,17L97,128Z"/>'   # Phosphor caret-left, bold
CLOSE = '<path d="M208.49,191.51a12,12,0,0,1-17,17L128,145,64.49,208.49a12,12,0,0,1-17-17L111,128,47.51,64.49a12,12,0,0,1,17-17L128,111l63.51-63.52a12,12,0,0,1,17,17L145,128Z"/>'   # Phosphor x, bold


# Map symbols, drawn for this page in one stroke weight (24-unit grid), as a map legend keys them.
MS_PHONE = '<rect x="7" y="2.5" width="10" height="19" rx="2"/><path d="M10.5 18.5h3"/>'
MS_WATCH = '<circle cx="12" cy="12" r="6"/><path d="M9 6.6 10 2.5h4l1 4.1M9 17.4l1 4.1h4l1-4.1M12 9v3l2 1.5"/>'
MS_TRAIL = '<path d="M3 20c4-1 6-5 9-7s5-6 8-9" stroke-dasharray="2.6 2.4"/><circle cx="20.5" cy="3.8" r="1.6"/><path d="M2.5 21.5h4"/>'
MS_PROFILE = '<path d="M3 17l4.5-6 3.5 3.5 4-7 6 8.5M3 21h18"/>'
MS_HUT = '<path d="M3.5 11.5 12 4l8.5 7.5M5.5 10v10.5h13V10M10 20.5V15h4v5.5"/>'

def msym(paths, cls=""):
    return (f'<svg{" class=" + chr(34) + cls + chr(34) if cls else ""} viewBox="0 0 24 24" fill="none" stroke="currentColor" '
            f'stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{paths}</svg>')


def icon(paths, cls=""):
    return f'<svg{" class=" + chr(34) + cls + chr(34) if cls else ""} viewBox="0 0 256 256" fill="currentColor" aria-hidden="true">{paths}</svg>'


# The app section: one phone you can use. Screens are tall captures from the Android emulator with demo data;
# the bottom bar images come from the same captures.
SCREENS = {
    "now": ("Pantalla Ara: la glucosa del sensor, la tendència, l'antiguitat de la lectura, la corba de 24 hores i el camí de la dada.",
            "Pantalla Ahora: la glucosa del sensor, la tendencia, la antigüedad de la lectura, la curva de 24 horas y el camino del dato.",
            "Now screen: sensor glucose, trend, reading age, the 24-hour curve and the data path."),
    "sessions": ("Pantalla Sessions: les sortides desades amb durada i glucosa mitjana.",
                 "Pantalla Sesiones: las salidas guardadas con duración y glucosa media.",
                 "Sessions screen: saved workouts with duration and average glucose."),
    "session": ("Detall d'una sortida: dades, anotació de 20 g de CH amb el canvi de glucosa, i les corbes de glucosa, intensitat, desnivell i pols.",
                "Detalle de una salida: datos, anotación de 20 g de HC con el cambio de glucosa, y las curvas de glucosa, intensidad, desnivel y pulso.",
                "Workout detail: data, a 20 g carb entry with the glucose change, and the glucose, intensity, elevation and heart rate curves."),
    "settings": ("Pantalla Ajustos: font de dades, Garmin, franja de glucosa, idioma i exportació.",
                 "Pantalla Ajustes: fuente de datos, Garmin, rango de glucosa, idioma y exportación.",
                 "Settings screen: data source, Garmin, glucose range, language and export."),
}


def webp_size(path):
    """Width and height of a WebP file (lossy VP8, lossless VP8L or extended VP8X)."""
    d = path.read_bytes()[:30]
    kind = d[12:16]
    if kind == b"VP8 ":
        return int.from_bytes(d[26:28], "little") & 0x3FFF, int.from_bytes(d[28:30], "little") & 0x3FFF
    if kind == b"VP8L":
        v = int.from_bytes(d[21:25], "little")
        return (v & 0x3FFF) + 1, ((v >> 14) & 0x3FFF) + 1
    return int.from_bytes(d[24:27], "little") + 1, int.from_bytes(d[27:30], "little") + 1


PHONES = {"android": "img/app", "ios": "img/iphone"}   # folders under web/


def screen_imgs(platform, key):
    folder = PHONES[platform]
    out = []
    for lg, a in zip(("ca", "es", "en"), SCREENS[key]):
        w, h = webp_size(WEB / folder / f"{lg}-{key}.webp")
        out.append(f'<img class="l l-{lg}" lang="{lg}" src="{folder}/{lg}-{key}.webp" width="{w}" height="{h}" loading="lazy" decoding="async" alt="{a.replace(chr(34), "&quot;")}">')
    return "".join(out)


def nav_imgs(platform, key):
    folder = PHONES[platform]
    out = []
    for lg in ("ca", "es", "en"):
        w, h = webp_size(WEB / folder / f"{lg}-nav-{key}.webp")
        out.append(f'<img class="l l-{lg}" src="{folder}/{lg}-nav-{key}.webp" width="{w}" height="{h}" loading="lazy" decoding="async" alt="">')
    return "".join(out)


def phone(platform):
    folder = PHONES[platform]
    sw, sh = webp_size(WEB / folder / "status.webp")
    p = platform
    return f'''<figure class="device {p}" data-platform="{p}">
        <div class="screen">
          <img class="sbar" src="{folder}/status.webp" width="{sw}" height="{sh}" alt="">
          <div class="scroller" tabindex="0" role="region" aria-labelledby="app-title">
            <div class="view" data-view="now" role="tabpanel" id="{p}-now" aria-labelledby="{p}-tab-now">{screen_imgs(p, "now")}</div>
            <div class="view" data-view="sessions" role="tabpanel" id="{p}-sessions" aria-labelledby="{p}-tab-sessions" hidden>{screen_imgs(p, "sessions")}<button type="button" class="hot open" data-go="session"><span class="sr-only">{t("Obre la sortida", "Abre la salida", "Open the workout")}</span></button></div>
            <div class="view" data-view="session" hidden><button type="button" class="back" data-go="sessions">{icon(BACK)}<span class="sr-only">{t("Torna a Sessions", "Vuelve a Sesiones", "Back to Sessions")}</span></button>{screen_imgs(p, "session")}</div>
            <div class="view" data-view="settings" role="tabpanel" id="{p}-settings" aria-labelledby="{p}-tab-settings" hidden>{screen_imgs(p, "settings")}</div>
          </div>
          <div class="tabbar">
            <div class="navimg" data-for="now">{nav_imgs(p, "now")}</div>
            <div class="navimg" data-for="sessions" hidden>{nav_imgs(p, "sessions")}</div>
            <div class="navimg" data-for="settings" hidden>{nav_imgs(p, "settings")}</div>
            <span id="{p}-tabs-label" hidden>{t("Pantalles de l’app", "Pantallas de la app", "App screens")}</span>
            <div class="tabs" role="tablist" aria-labelledby="{p}-tabs-label">
              <button type="button" role="tab" id="{p}-tab-now" data-go="now" aria-controls="{p}-now" aria-selected="true"><span class="sr-only">{t("Ara", "Ahora", "Now")}</span></button>
              <button type="button" role="tab" id="{p}-tab-sessions" data-go="sessions" aria-controls="{p}-sessions" aria-selected="false" tabindex="-1"><span class="sr-only">{t("Sessions", "Sesiones", "Sessions")}</span></button>
              <button type="button" role="tab" id="{p}-tab-settings" data-go="settings" aria-controls="{p}-settings" aria-selected="false" tabindex="-1"><span class="sr-only">{t("Ajustos", "Ajustes", "Settings")}</span></button>
            </div>
          </div>
        </div>
      </figure>'''


def policy(file):
    """The three language sections of a policy page (web/<file>), for a dialog on this page.
    The pages stay the source and keep working on their own."""
    html = (WEB / file).read_text()
    out = []
    for lg in ("ca", "es", "en"):
        m = re.search(r'<section id="%s" lang="%s">(.*?)</section>' % (lg, lg), html, re.S)
        body = re.sub(r"\s*<h2>.*?</h2>", "", m.group(1), count=1)
        body = body.replace('<button type="button" data-copy=', '<button type="button" class="copy" data-copy=')
        body = body.replace(' style="color: var(--clay)"', "")
        out.append(f'<div class="l l-{lg}" lang="{lg}">{body}</div>')
    return "".join(out)


def policy_dialog(key, file, title, updated):
    return f'''<dialog class="policy" id="dlg-{key}" aria-labelledby="dlg-{key}-title">
    <div class="policy-head">
      <h2 id="dlg-{key}-title">{title}</h2>
      <button type="button" class="policy-close" data-close>{icon(CLOSE)}<span class="sr-only">{t("Tanca", "Cierra", "Close")}</span></button>
    </div>
    <p class="policy-updated">{updated}</p>
    <div class="policy-body">{policy(file)}</div>
  </dialog>'''


P_LINK = '<a href="#problemes">'   # kept outside f-string expressions (no # allowed there)

MAIL = "<a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>"   # kept outside f-string expressions (no backslashes there)

# Hero pieces, shared by the guide and the presentation page.
HERO_H1 = f"""<h1 id="hero-title">{t("Tu no afluixis.<br> La glucosa, a la vista.<br> La suor, cosa teva.",
               "Tú no aflojes.<br> La glucosa, a la vista.<br> El sudor, cosa tuya.",
               "Don't ease off.<br> Glucose in sight.<br> The sweat's on you.")}</h1>"""
HERO_INTRO = f"""{t("El teu sensor ja fa la lectura. Glycosport te la mostra al rellotge mentre entrenes, d'un cop d'ull i sense perdre el ritme.",
           "Tu sensor ya hace la lectura. Glycosport te la muestra en el reloj mientras entrenas, de un vistazo y sin perder el ritmo.",
           "Your sensor already takes the reading. Glycosport shows it on your watch while you train, at a glance and without breaking stride.", "p", "lede")}"""
HERO_NOTE = f"""{t("Disponible per a Garmin compatibles. Treballem per arribar a més rellotges.",
           "Disponible para Garmin compatibles. Trabajamos para llegar a más relojes.",
           "Available on compatible Garmin watches. We're working to reach more watches.", "p", "lead")}"""
HERO_AFTER = f"""{t("I quan acabes? La glucosa queda registrada al costat de les teves mètriques esportives. Repassa què ha passat, entén millor com respon el teu cos i prepara't amb més informació per a la propera.",
           "¿Y cuando terminas? La glucosa queda registrada junto a tus métricas deportivas. Repasa qué ha pasado, entiende mejor cómo responde tu cuerpo y prepárate con más información para la próxima.",
           "And when you finish? Your glucose is recorded next to your sports metrics. Look back at what happened, understand better how your body responds and go into the next one better informed.", "p")}"""
HERO_SUB = f"""{t("Amb iPhone o Android. Al rellotge, el Glance per mirar&#8209;la des de l'esfera i el Data Field per dur&#8209;la dins l'activitat, sigui quin sigui l'esport.",
           "Con iPhone o Android. En el reloj, el Glance para mirarla desde la esfera y el Data Field para llevarla dentro de la actividad, sea cual sea el deporte.",
           "iPhone or Android. On the watch, the Glance to check it from the watch face and the Data Field to carry it inside your activity, whatever the sport.", "p")}"""
HERO_STATEMENT = t("Només llegeix. No controla mai la bomba.", "Solo lee. Nunca controla la bomba.", "Read only. It never controls the pump.", "p", "statement")
HERO_TRUST = t("No calcula dosis: la bomba, el sensor i les seves alarmes són sempre la referència. Un projecte personal: tinc diabetis tipus 1 i el vaig fer per veure la glucosa durant l'activitat sense aturar-me. El faig servir amb la MiniMed&nbsp;780G i un Garmin Enduro&nbsp;3.", "No calcula dosis: la bomba, el sensor y sus alarmas son siempre la referencia. Un proyecto personal: tengo diabetes tipo 1 y lo hice para ver la glucosa durante la actividad sin pararme. Lo uso con la MiniMed&nbsp;780G y un Garmin Enduro&nbsp;3.", "It doesn't calculate doses: the pump, the sensor and their alarms are always the reference. A personal project: I have type 1 diabetes and built it to see my glucose during activity without stopping. I use it with a MiniMed&nbsp;780G and a Garmin Enduro&nbsp;3.", "p")
HERO_JOIN = f"""<div class="download">
          {t("Descarrega-la", "Descárgala", "Download", "p", "soon") if len(missing) < len(STORES) else t("Aviat a les botigues", "Pronto en las tiendas", "Coming soon to the stores", "p", "soon")}
          <div class="stores">
            {store_button("apple", "App Store", t("iPhone", "iPhone", "iPhone"), MS_PHONE)}
            {store_button("google", "Google Play", t("Android", "Android", "Android"), MS_PHONE)}
            {store_button("garmin", "Connect IQ", t("Rellotge Garmin", "Reloj Garmin", "Garmin watch"), MS_WATCH)}
          </div>
        </div>"""
HERO_WATCH = f"""<div class="watch-stage">
        <div class="watch" id="watch" role="img">
          <div class="glance">
            <div class="name">Glycosport</div>
            <div class="value" id="w-value">128</div>
            <svg class="arrow" id="w-arrow" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 18 L18 6 M9 6 H18 V15" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>
            <div class="age" id="w-age"></div>
          </div>
        </div>

      </div>"""
# The example outing: 6 hours up to Kala Patthar and back. Carb entries (minute, grams) are
# drawn on the plot and read back by the page script from data-at.
RIDE_MIN = 360
CARBS = [(75, 20), (165, 30), (284, 20)]
CARB_LINES = "".join(f'<line class="p-carbs" data-at="{at}" y1="0" y2="240" stroke="var(--carbs)" stroke-width="1.5" stroke-dasharray="5 4" vector-effect="non-scaling-stroke"></line>' for at, _ in CARBS)
CARB_LABELS = "".join(f'<span class="mark-label" data-at="{at}">{t(f"CH {g} g", f"HC {g} g", f"Carbs {g} g")}</span>' for at, g in CARBS)
TICKS = "".join(f'<span class="tick" style="left:{(24 + m / RIDE_MIN * 952) / 10:.2f}%">{m // 60 if m else 0}{" h" if m else ""}</span>' for m in range(0, RIDE_MIN, 60)) + '<span class="tick end" style="right:1.4%">6 h</span>'
HERO_SESSION = f"""<figure class="session">
        <div class="session-head">
          {t("Exemple: una sortida de 6 hores", "Ejemplo: una salida de 6 horas", "Example: a 6-hour outing", "span", "title")}
          <span class="mini" id="s-mini" aria-hidden="true"></span>
          <span class="clock" id="s-clock">0 min</span>
        </div>
        {t("Arrossega sobre la corba per veure el rellotge a cada minut.", "Arrastra sobre la curva para ver el reloj en cada minuto.", "Drag across the curve to see the watch at each minute.", "p", "hint")}
        <div class="plot" id="plot">
          <svg viewBox="0 0 1000 240" preserveAspectRatio="none" aria-hidden="true">
                        <rect id="p-band" x="0" width="1000" fill="var(--band)"></rect>
            <path id="p-terrain" fill="var(--terrain)"></path>
            <rect id="p-gap" y="0" height="240" fill="var(--gap)"></rect>
            {CARB_LINES}
            <path id="p-glucose" fill="none" stroke="var(--glucose)" stroke-width="4" stroke-linejoin="round" stroke-linecap="round" vector-effect="non-scaling-stroke"></path>
          </svg>
          <span class="thr" id="thr-high">180</span>
          <span class="thr" id="thr-low">70</span>
          <span class="gap-label" id="gap-label">{t("Sense dades noves", "Sin datos nuevos", "No new data")}</span>
          {CARB_LABELS}
          {TICKS}
          <div class="cursor" id="s-cursor"></div>
          <div class="read" id="s-read"></div>
          <div class="dot" id="s-dot"></div>
          <input type="range" id="scrub" min="0" max="{RIDE_MIN}" step="1" value="0" aria-label="Minut de la sortida d'exemple">
        </div>
        <div class="ride-foot">
        <ul class="legend">
            <li><i style="--dot:var(--range-in)"></i>{t("En rang", "En rango", "In range")}</li>
            <li><i style="--dot:var(--range-high)"></i>{t("Per sobre", "Por encima", "Above")}</li>
            <li><i style="--dot:var(--range-critical)"></i>{t("Per sota o &gt;250", "Por debajo o &gt;250", "Below or &gt;250")}</li>
            <li><span class="chip warn-chip">12 min</span>{t("lectura antiga", "lectura antigua", "old reading")}</li>
            <li><span class="chip">--</span>{t("cap lectura recent", "ninguna lectura reciente", "no recent reading")}</li>
          </ul>
          <button type="button" class="replay" id="replay" data-playing="true"><span class="if-play">{t("Atura", "Detén", "Pause")}</span><span class="if-stop">{t("Torna-la a reproduir", "Vuelve a reproducirla", "Play it again")}</span></button>
        </div>
        <figcaption class="session-foot">
          <span class="keys">
            <span><b style="--k:var(--glucose)"></b>{t("Glucosa", "Glucosa", "Glucose")}</span>
            <span><b class="area" style="--k:var(--band)"></b>{t("Franja 70-180", "Rango 70-180", "Range 70-180")}</span>
            <span><b class="area" style="--k:var(--terrain)"></b>{t("Desnivell", "Desnivel", "Elevation")}</span>
            <span><b class="ring"></b>{t("Lectura que veu el rellotge", "Lectura que ve el reloj", "Reading the watch shows")}</span>
            <span><b class="dash"></b>{t("Anotació de CH", "Anotación de HC", "Carb entry")}</span>
            <span><b class="area" style="--k:var(--gap); box-shadow: inset 0 0 0 1px var(--line)"></b>{t("Sense dades noves", "Sin datos nuevos", "No new data")}</span>
          </span>
          {t("Al tram gris no arriba cap lectura nova: el rellotge no ho amaga, l'antiguitat es posa groga i després surt «&#8209;&#8209;». Mentrestant, les alarmes de la bomba i del sensor continuen funcionant. El rellotge només ho mostra; qui avisa són la bomba i el sensor.",
             "En el tramo gris no llega ninguna lectura nueva: el reloj no lo oculta, la antigüedad se pone amarilla y después sale «&#8209;&#8209;». Mientras tanto, las alarmas de la bomba y del sensor siguen funcionando. El reloj solo lo muestra; quien avisa son la bomba y el sensor.",
             "In the grey stretch no new reading arrives: the watch doesn't hide it, the age turns yellow and then shows «&#8209;&#8209;». Meanwhile the pump and sensor alarms keep working. The watch only shows it; the pump and sensor are what warn you.")}
        </figcaption>
      </figure>"""


# The whole stylesheet, one layer. Type in rem (12 / 14 / 17 / 20 / 22 / 40 / 76 px).
CSS = """/* Hallmark · shape: Conversational FAQ (draw 3c3ac0) · genre: editorial · theme: brand · redesign: full
 * paper: oklch(97.5% 0.004 122) · accent: oklch(64.8% 0.103 47) · display: IBM Plex Sans Condensed · body: IBM Plex Sans · hero: Stage · nav: edge-aligned · footer: letter close · signature: the watch counting glucose through a 6-hour outing over the real relief, the reading's age always shown
 * axes: light/display-condensed/warm · posture: Restrained · contrast: pass · fold: pass · v2.0.0 */
/* Hallmark · pre-emit critique: P4 H4 E4 S5 R4 V4 · weakest: H, the guide is long; it moved to its own page so the landing keeps one question per screen */
/* Hallmark · hero-review: fix · 5 findings · 4 resolved 1 partial · the trail keeps its place on the real terrain; the pin now stays inside the hero */
/* Hallmark · dropped #guia, #rellotges, #accessos, #inici, #avis, .jump, .jump-slot, #os-pick · the nav's guide link and the guide page replace the old index strip, the phone picker lives on the guide page where the script finds it, and the disclaimer now answers És segur */
/* Hallmark · finish-review: subagent · 8 findings · 7 resolved 1 answered (58) · gap: the read-only line and a troubleshooting link are no longer in the first screen */
/* Hallmark · waive 26b · not a form control, no aria-disabled anywhere · the languages, the phone picker, the replay and copy buttons are always available, so no disabled state exists */
/* Product colours are fixed by the apps and the watch, never reassigned to decoration. */
:root {
  color-scheme: light;
  --ink: var(--color-ink);
  --muted: var(--color-muted);
  --line: var(--color-rule);
  --clay: var(--color-accent);  /* the brand, and the route */
  --link: oklch(52.2% 0.104 44);  /* clay deepened for text: 4.5:1 on paper */
  --paper: var(--color-paper);
  --sheet: var(--color-paper-2);
  --band-paper: var(--color-paper-3);
  --font-label: var(--font-display);
  --font-num: var(--font-outlier);
  --nav-h: 84px;
  --face: #0E1311;  /* watch face, as in the app */
  --white: #FCFDFC;  /* white tinted toward pine: text on dark */
  --face-ink: var(--white);
  --face-muted: #A7AFA6;
  --carbs: #C2410C;
  --glucose: #2B8AC0;
  --high-ink: #B83C0C;  /* above range, as text on paper: 5.3:1 */
  --low-ink: #D1004A;
  --band: rgba(47, 143, 78, .10);
  --terrain: #E2D8C8;
  --gap: color-mix(in srgb, var(--ink) 7%, transparent);
  --carbs-on-dark: #FF8A5C;  /* carbs, insulin and the old-reading yellow as the watch shows them */
  --insulin-on-dark: #C3A6FF;
  --warn-on-dark: #E8C547;
  --contour: #7A5634;  /* 100 m contours */
  --contour-index: #6A4426;  /* 500 m index contours */
  --graticule: rgba(43, 108, 160, .55);
  --device: #121614;  /* phone body */
  --range-in: #FFFFFF;  /* the watch's own range colours, exactly as on the device */
  --range-high: #FF5500;
  --range-critical: #FF0055;
}
body:not([data-lang]) .l:not(.l-ca), body[data-lang="ca"] .l:not(.l-ca), body[data-lang="es"] .l:not(.l-es), body[data-lang="en"] .l:not(.l-en) {
  display: none !important;
}
body { font-size: 1.0625rem; line-height: 1.6; }
a { color: var(--link); }
a:hover { text-decoration-thickness: 2px; }
strong { font-weight: 600; }
.sr-only { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
.lead { color: var(--muted); }

/* Nav: the mark at one edge, the guide and the languages at the other */
.nav { display: flex; align-items: center; justify-content: space-between; gap: var(--space-md); min-height: var(--nav-h); }
.logo-link { display: block; line-height: 0; padding-block: var(--space-xs); }
.logo {
  display: block;
  width: 72px;
  aspect-ratio: 1002 / 780;
  background: var(--ink);
  -webkit-mask: __LOGO__ center / contain no-repeat;
  mask: __LOGO__ center / contain no-repeat;
}
.nav-links { display: flex; align-items: center; gap: var(--space-md); }
.nav-links > a { display: inline-flex; align-items: center; min-height: 44px; color: var(--ink); font-weight: 500; text-decoration: none; white-space: nowrap; }
.nav-links > a:hover { text-decoration: underline; text-decoration-color: var(--clay); }
.langs { display: flex; }
.langs a { display: grid; place-items: center; min-width: 40px; min-height: 44px; color: var(--muted); font-size: var(--text-sm); font-weight: 500; text-decoration: none; }
.langs a:hover { color: var(--ink); }
.langs a[aria-current] { color: var(--ink); text-decoration: underline; text-decoration-color: var(--clay); text-decoration-thickness: 2px; text-underline-offset: .35em; }

/* Hero: the copy on paper, the real relief behind, the watch on the trail */
.hero { position: relative; }
.hero-inner { position: relative; z-index: 2; }
.hero-copy { display: grid; gap: var(--space-lg); padding-block: var(--space-lg) var(--space-xl); }
.hero h1 { max-width: none; font-size: clamp(2rem, 2.4vw + 1.3rem, 3.75rem); line-height: 1.02; }
.hero .lede { max-width: 34ch; font-size: var(--text-lead); line-height: 1.45; }
.hero-field { position: relative; height: clamp(320px, 86vw, 520px); overflow: hidden; border-block: 1px solid var(--line); }
.topo, .route { position: absolute; inset: 0; width: 100%; height: 100%; display: block; }
.topo .ct { fill: none; stroke: var(--contour); stroke-width: .8; opacity: .45; }
.topo .ix { fill: none; stroke: var(--contour-index); stroke-width: 1.5; opacity: .8; }
.route .trail { fill: none; stroke: var(--clay); stroke-width: 7; stroke-linecap: round; stroke-linejoin: round; stroke-dasharray: var(--len) var(--len); stroke-dashoffset: 0; }
.route .trail.halo { stroke: var(--sheet); stroke-width: 15; opacity: .9; }
.route .stop { fill: var(--paper); stroke: var(--ink); stroke-width: 2.5; }
.route .peak { fill: var(--ink); }
.route text { fill: var(--ink); paint-order: stroke; stroke: color-mix(in srgb, var(--white) 85%, transparent); stroke-width: 4px; stroke-linejoin: round; }
.route .graticule path { fill: none; stroke: var(--graticule); stroke-width: 1; }
.route .graticule text, .route .scale { display: none; }
.route .north path { fill: none; stroke: var(--ink); stroke-width: 3; stroke-linecap: round; stroke-linejoin: round; }
.route .north text { font: 700 24px var(--font-label); text-anchor: middle; }
.route .pin { fill: var(--pinc, var(--clay)); stroke: var(--white); stroke-width: 5; }
@media (max-width: 760px) {
  .route text { stroke-width: 10px; }
  .route .north { transform: translate(1235px, 190px); }
  .route .north text { font-size: 52px; }
  .route .stop { r: 22px; }
  .route .trail { stroke-width: 12; }
  .route .trail.halo { stroke-width: 24; }
}
.hero-field .watch-stage { position: absolute; right: var(--space-md); top: var(--space-lg); z-index: 2; }

/* Store rows: one per platform, a link once the store page exists */
.download { display: grid; gap: var(--space-xs); }
.download > .soon { color: var(--muted); font-size: var(--text-sm); }
.stores { display: grid; border-top: 1px solid var(--ink); }
.store {
  display: grid;
  grid-template-columns: 24px minmax(0, 1fr) auto;
  align-items: center;
  gap: var(--space-sm);
  min-height: 56px;
  padding-block: var(--space-xs);
  border-bottom: 1px solid var(--line);
  color: var(--ink);
  text-decoration: none;
  font: 600 1rem/1.15 var(--font-body);
}
.store svg { width: 24px; height: 24px; color: var(--clay); }
.store small { display: block; font: 400 var(--text-xs)/1.3 var(--font-body); color: var(--muted); }
a.store { padding-inline: var(--space-sm); background: var(--ink); color: var(--paper); border-bottom-color: var(--paper); }
a.store small { color: color-mix(in srgb, var(--paper) 75%, transparent); }
a.store:hover { background: var(--color-ink-2); }
a.store:active { transform: translateY(1px); }
.soon-tag { font-size: var(--text-sm); color: var(--muted); }

/* The watch: a round detail over the map, as on the wrist */
.watch-stage { display: flex; flex-direction: column; align-items: center; }
.watch {
  position: relative;
  width: 148px;
  aspect-ratio: 1;
  border-radius: 50%;
  background: var(--face);
  display: grid;
  place-items: center;
  color: var(--face-ink);
  box-shadow: 0 0 0 5px var(--sheet), 0 12px 28px -10px color-mix(in srgb, var(--ink) 45%, transparent);
}
.glance { width: 74%; display: grid; grid-template-columns: 1fr auto; row-gap: var(--space-3xs); align-items: center; }
.glance .name { grid-column: 1 / -1; font: 600 11px var(--font-label); color: var(--face-muted); }
.glance .value { font: 700 42px/1 var(--font-label); letter-spacing: -.02em; color: var(--v, var(--white)); font-variant-numeric: tabular-nums; }
.glance .arrow { width: 24px; height: 24px; color: var(--v, var(--white)); transition: transform .3s var(--ease-out); }
.glance .age { grid-column: 1 / -1; font: 600 12px/1.25 var(--font-label); color: var(--a, var(--white)); min-height: 2.6em; }
.glance .saved { display: block; color: var(--carbs-on-dark); }

/* The example outing, right under the map: glucose drawn over the elevation */
.ride { padding-block: var(--space-xl) var(--space-3xl); }
.session { margin: 0; }
.session-head { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: baseline; gap: var(--space-xs) var(--space-sm); margin-bottom: var(--space-xs); }
.session-head .title { flex-basis: 100%; font: 600 var(--text-title)/1.2 var(--font-display); }
.session-head .clock { order: 2; font: 500 1.125rem/1 var(--font-num); font-variant-numeric: tabular-nums; }
.hint { margin: 0 0 var(--space-sm); font-size: var(--text-sm); color: var(--muted); }
.plot { position: relative; height: clamp(180px, 22vw, 260px); background: var(--sheet); border: 1px solid var(--line); cursor: ew-resize; touch-action: pan-y; }
.plot:has(input:focus-visible) { outline: 2px solid var(--color-focus); outline-offset: 3px; }
.plot svg { position: absolute; inset: 0; width: 100%; height: 100%; display: block; }
.plot input { position: absolute; inset: 0; width: 100%; height: 100%; margin: 0; opacity: 0; cursor: ew-resize; }
.plot .tick, .plot .thr, .plot .mark-label { position: absolute; font: 500 .75rem var(--font-num); color: var(--muted); pointer-events: none; font-variant-numeric: tabular-nums; }
.plot .tick { bottom: 6px; transform: translateX(-50%); }
.plot .tick.end { transform: none; }
.plot .thr { right: 10px; transform: translateY(-50%); }
.plot .mark-label { top: 8px; transform: translateX(6px); color: var(--carbs); font-weight: 600; }
.plot .gap-label { display: none; position: absolute; top: 8px; transform: translateX(-50%); font-size: .75rem; color: var(--muted); pointer-events: none; white-space: nowrap; }
.cursor { position: absolute; top: 0; bottom: 0; width: 1px; margin-left: -1px; background: var(--ink); opacity: .35; pointer-events: none; }
.dot { position: absolute; width: 16px; height: 16px; translate: -50% -50%; border-radius: 50%; background: var(--dotc, var(--ink)); box-shadow: 0 0 0 3px var(--sheet), 0 0 0 4px var(--ink); pointer-events: none; }
.read { position: absolute; width: 12px; height: 12px; translate: -50% -50%; border-radius: 50%; border: 2px solid var(--ink); background: var(--sheet); pointer-events: none; }
.read[hidden] { display: none; }
.ride-foot { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: var(--space-sm) var(--space-lg); margin-top: var(--space-sm); }
.legend { display: flex; flex-wrap: wrap; gap: var(--space-2xs) var(--space-md); margin: 0; padding: 0; list-style: none; font-size: var(--text-sm); color: var(--muted); }
.legend li { display: inline-flex; gap: var(--space-xs); align-items: center; }
.legend i { width: 10px; height: 10px; border-radius: 50%; background: var(--dot); box-shadow: 0 0 0 2px var(--face); }
.chip { display: inline-block; font: 500 .75rem/1.4 var(--font-num); color: var(--white); background: var(--face); padding: var(--space-3xs) var(--space-xs); }
.warn-chip { color: var(--warn-on-dark); }
.replay {
  position: relative;
  min-height: 44px;
  font: 500 var(--text-sm) var(--font-body);
  color: var(--ink);
  background: transparent;
  border: 1px solid var(--ink);
  padding: var(--space-xs) var(--space-md);
  cursor: pointer;
  white-space: nowrap;
}
.replay:hover { background: var(--sheet); }
.replay:active { transform: translateY(1px); }
.replay[data-playing="true"] .if-stop, .replay[data-playing="false"] .if-play { display: none; }
.mini { display: block; flex-basis: 100%; order: 1; white-space: nowrap; font: 500 .9375rem var(--font-num); font-variant-numeric: tabular-nums; }
.mini b { font: 600 1.25rem/1 var(--font-num); }
.mini .tr { display: inline-block; width: .9em; height: .9em; vertical-align: -.08em; margin-left: var(--space-2xs); }
body.watch-on .mini { visibility: hidden; }
.session-foot { display: grid; gap: var(--space-sm); margin-top: var(--space-md); font-size: var(--text-sm); color: var(--muted); }
.session-foot > :last-child { max-width: 72ch; }
.keys { display: flex; flex-wrap: wrap; gap: var(--space-xs) var(--space-md); }
.keys span { display: inline-flex; align-items: center; gap: var(--space-xs); }
.keys b { display: inline-block; width: 18px; height: 3px; background: var(--k); }
.keys b.dash { background: repeating-linear-gradient(90deg, var(--carbs) 0 5px, transparent 5px 9px); height: 2px; }
.keys b.area { height: 10px; }
.keys b.ring { width: 10px; height: 10px; border-radius: 50%; border: 2px solid var(--ink); background: var(--sheet); }

/* The index strip: under the outing, pinned to the top once scrolled past */
.jump { display: flex; border-block: 1px solid var(--ink); background: var(--paper); }
.jump a { flex: 1 1 0; display: grid; place-items: center; min-height: 52px; padding: var(--space-xs) var(--space-sm); text-align: center; color: var(--ink); font: 600 1.0625rem/1.2 var(--font-display); text-decoration: none; white-space: nowrap; transition: background-color var(--dur-short) var(--ease-out); }
.jump a + a { border-left: 1px solid var(--line); }
.jump a:hover { background: var(--sheet); }
.jump a[aria-current] { background: var(--ink); color: var(--paper); }
.jump .full { display: none; }
.jump.stuck { position: fixed; top: 0; left: 0; right: 0; width: calc(min(100%, var(--container)) - 2 * var(--gutter)); margin-inline: auto; z-index: var(--z-sticky-nav); border-top: 0; box-shadow: 0 2px 10px color-mix(in srgb, var(--ink) 8%, transparent); }
@media print { .jump.stuck { position: static; } }

/* Questions: the page answers what a careful athlete would ask, one per screen */
.qa { display: grid; gap: var(--space-xl) var(--gap-columns); padding-block: var(--section-gap-s); border-top: 1px solid var(--line); scroll-margin-top: var(--space-lg); }
.qa > * { min-width: 0; }
.qa > h2 { max-width: 16ch; font-size: clamp(2rem, 1.4vw + 1.25rem, 2.75rem); }
.answer { display: grid; gap: var(--space-lg); align-content: start; }
.answer > p { max-width: 62ch; }
.band { background: var(--band-paper); }
.band > .qa { border-top: 0; padding-block: var(--section-gap); }
#caracteristiques { border-top: 0; padding-top: var(--space-xl); }
#seguretat { padding-block: var(--section-gap-l); }

/* Data path: two routes with stations */
.paths { display: grid; gap: var(--space-xl); }
.path h3 { margin-bottom: var(--space-md); }
.path p { color: var(--muted); max-width: 40rem; margin: var(--space-md) 0 0; }
.chain { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; }
.chain li { flex: 1 1 0; min-width: 0; position: relative; padding: 0 0 20px 32px; font: 600 1rem/1.3 var(--font-label); }
.chain li small { display: block; font: 400 var(--text-xs)/1.35 var(--font-body); color: var(--muted); margin-top: var(--space-3xs); }
.chain li::before { content: ""; position: absolute; left: 0; top: 2px; z-index: 1; width: 13px; height: 13px; border-radius: 50%; border: 2px solid var(--ink); background: var(--paper); }
.chain li:not(:last-child)::after { content: ""; position: absolute; top: 15px; bottom: -2px; left: 5.5px; width: 3px; background: var(--ink); }
.chain li.slow:not(:last-child)::after { width: 2px; left: 6px; background: repeating-linear-gradient(180deg, var(--ink) 0 7px, transparent 7px 12px); }
.chain li.app::before { width: 17px; height: 17px; top: 0; left: -2px; border-radius: 0; background: var(--clay); border-color: var(--ink); }
.chain li:last-child::before { background: var(--ink); }

/* What it does: named moments, term and answer */
.features { display: grid; border-top: 1px solid var(--ink); }
.feature { display: grid; grid-template-columns: 24px minmax(0, 1fr); column-gap: var(--space-sm); align-items: baseline; padding-block: var(--space-lg); border-bottom: 1px solid var(--line); }
.feature .ficon { width: 24px; height: 24px; color: var(--clay); align-self: start; margin-top: var(--space-2xs); }
.feature h3 { margin: 0; }
.feature p { grid-column: 2; margin: var(--space-xs) 0 0; color: var(--muted); max-width: 52ch; }

/* The app: one phone you can use */
.app-pick { display: flex; }
.os-pick button {
  min-height: 44px;
  padding: 0 var(--space-md);
  font: 600 .9375rem var(--font-body);
  color: var(--ink);
  background: transparent;
  border: 1px solid var(--ink);
  cursor: pointer;
}
.os-pick button + button { border-left: 0; }
.os-pick button:hover { background: var(--sheet); }
.os-pick button:active { transform: translateY(1px); }
.os-pick button[aria-pressed="true"] { background: var(--ink); color: var(--paper); }
body[data-os="ios"] .os-android, body[data-os="android"] .os-ios { display: none !important; }
.os-line { display: block; }
.devices { justify-self: center; }
.device { margin: 0 auto; width: min(320px, 82vw); padding: var(--space-sm); border-radius: 44px; background: var(--device); box-shadow: 0 30px 60px -20px color-mix(in srgb, var(--ink) 35%, transparent), 0 0 0 1px color-mix(in srgb, var(--ink) 14%, transparent); }
.device.ios { border-radius: 56px; }
.screen { position: relative; aspect-ratio: 1080 / 2400; border-radius: 34px; overflow: hidden; background: var(--paper); display: flex; flex-direction: column; text-align: left; }
.device.ios .screen { aspect-ratio: 1206 / 2622; border-radius: 46px; }
.screen img { display: block; width: 100%; height: auto; }
.screen .sbar, .tabbar { flex: none; }
.tabbar { position: relative; }
.scroller { flex: 1; min-height: 0; overflow-y: auto; scrollbar-width: none; overscroll-behavior: auto; -webkit-mask-image: linear-gradient(var(--ink) calc(100% - 36px), transparent); mask-image: linear-gradient(var(--ink) calc(100% - 36px), transparent); }
.scroller::-webkit-scrollbar { display: none; }
.scroller:focus-visible { outline: 2px solid var(--color-focus); outline-offset: -3px; }
.scroller.at-end { -webkit-mask-image: none; mask-image: none; }
.view { position: relative; }
.hot { position: absolute; border: 0; padding: 0; background: transparent; cursor: pointer; border-radius: 12px; }
.hot:hover { background: color-mix(in srgb, var(--ink) 6%, transparent); }
.hot:focus-visible { outline: 2px solid var(--color-focus); outline-offset: 0; }
.hot.open { left: 4%; width: 92%; top: 38.7%; height: 9.7%; }
.device.ios .hot.open { left: 4%; width: 92%; top: 46.6%; height: 12.9%; }
.hot.open.hint { animation: tap-hint 1.6s var(--ease-in-out) 2; }
@keyframes tap-hint { 50% { background: color-mix(in srgb, var(--clay) 10%, transparent); box-shadow: 0 0 0 2px color-mix(in srgb, var(--clay) 45%, transparent) inset; } }
.back { position: sticky; top: var(--space-xs); z-index: 2; display: grid; place-items: center; width: 44px; height: 44px; margin: var(--space-xs) 0 calc(-44px - var(--space-xs)) var(--space-xs); border: 0; border-radius: 50%; background: var(--white); color: var(--ink); box-shadow: 0 1px 6px color-mix(in srgb, var(--ink) 18%, transparent); cursor: pointer; }
.back svg { width: 20px; height: 20px; }
.tabs { position: absolute; inset: 0 0 25% 0; display: grid; grid-template-columns: repeat(3, 1fr); }
.tabs button { position: relative; border: 0; background: transparent; cursor: pointer; }
.tabs button::after { content: ""; position: absolute; inset: -10px 0 0; }
.tabs button:hover { background: color-mix(in srgb, var(--ink) 4%, transparent); }
.tabs button:focus-visible { outline: 2px solid var(--color-focus); outline-offset: -3px; border-radius: 12px; }
.app-show[data-platform="ios"] .device.android, .app-show[data-platform="android"] .device.ios { display: none; }
.app-note { font-size: var(--text-sm); color: var(--muted); }

/* Does it work with mine: the needs, then the watches */
.need { list-style: none; padding: 0; margin: 0; display: grid; border-top: 1px solid var(--ink); }
.need li { padding: var(--space-md) 0 var(--space-md) var(--space-lg); position: relative; border-bottom: 1px solid var(--line); }
.need li::before { content: ""; position: absolute; left: 2px; top: 1.45em; width: 9px; height: 9px; background: var(--clay); }
.need strong { display: block; }
.need span.sub { color: var(--muted); font-size: .9375rem; }
.watches { display: grid; gap: var(--space-sm); }
.watches > p { color: var(--muted); font-size: .9375rem; }
.models summary { display: flex; flex-wrap: wrap; align-items: center; gap: 0 var(--space-xs); min-height: 44px; cursor: pointer; list-style: none; font-weight: 600; }
.models summary::-webkit-details-marker { display: none; }
.models summary::before, .more summary::before { content: ""; flex: none; width: 12px; height: 12px; margin-right: var(--space-xs); background: linear-gradient(var(--clay), var(--clay)) center / 100% 2px no-repeat, linear-gradient(var(--clay), var(--clay)) center / 2px 100% no-repeat; }
.models[open] summary::before, .more[open] summary::before { background-size: 100% 2px, 0 0; }
.models summary > span:last-child { flex-basis: 100%; padding-left: 20px; font-weight: 400; font-size: var(--text-sm); color: var(--muted); }
.families { display: grid; grid-template-columns: repeat(auto-fill, minmax(10.5rem, 1fr)); gap: var(--space-md) var(--space-lg); margin-top: var(--space-sm); padding-top: var(--space-md); border-top: 1px solid var(--line); }
.family h4 { margin: 0 0 var(--space-2xs); font: 600 1rem/1.3 var(--font-display); color: var(--link); }
.family ul { list-style: none; margin: 0; padding: 0; font-size: var(--text-sm); line-height: 1.5; }
.planned { color: var(--muted); font-size: var(--text-sm); }

/* Is it safe: the answer set as the statement it is */
.statement { font: 700 clamp(1.75rem, 1.5vw + 1rem, 2.5rem)/1.1 var(--font-display); letter-spacing: var(--tracking-display); color: var(--ink); max-width: 18ch; text-wrap: balance; }
.disclaimer { max-width: 44rem; padding: var(--space-lg); border: 1px solid var(--ink); background: var(--sheet); }
.disclaimer p { max-width: 40rem; }

/* Where to get it: the stores again, beside one last screen */
.close .download { max-width: 28rem; }
.last-screen { margin: 0; justify-self: center; width: min(300px, 76vw); aspect-ratio: 1206 / 1900; overflow: hidden; border-radius: 40px; box-shadow: 0 30px 60px -24px color-mix(in srgb, var(--ink) 30%, transparent); }
.last-screen img { width: 100%; height: auto; }

/* Letter close: the sign-off, then the colophon */
.letter { display: grid; gap: var(--space-xl); padding-block: var(--section-gap-s) var(--space-2xl); border-top: 1px solid var(--ink); }
.closing { font: 600 clamp(1.5rem, 1.2vw + 1rem, 2.25rem)/1.25 var(--font-display); max-width: 30ch; text-wrap: balance; }
.closing a, .trouble-foot a { overflow-wrap: anywhere; }
.sign { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-xs) var(--space-md); }
.mail { color: var(--ink); font-weight: 600; text-decoration-color: var(--clay); overflow-wrap: anywhere; }
.copy { position: relative; min-height: 36px; padding: var(--space-2xs) var(--space-sm); font: 500 var(--text-sm) var(--font-body); color: var(--ink); background: transparent; border: 1px solid var(--ink); cursor: pointer; }
.copy:hover { background: var(--sheet); }
.copy:active { transform: translateY(1px); }
.copy::after { content: ""; position: absolute; inset: -6px -4px; }
.colophon { display: flex; flex-wrap: wrap; gap: var(--space-xs) var(--space-lg); font-size: var(--text-sm); color: var(--muted); }
.colophon a { color: var(--ink); }

/* The guide: setup and troubleshooting, at the end of the page */
#os-pick { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-xs) 0; }
#os-pick > span { margin-right: var(--space-md); font-weight: 600; font-size: var(--text-sm); }
.steps { list-style: none; counter-reset: step; padding: 0; margin: 0; display: grid; max-width: 44rem; }
.steps > li { counter-increment: step; position: relative; display: grid; grid-template-columns: 34px minmax(0, 1fr); column-gap: var(--space-md); padding-bottom: var(--space-lg); }
.steps > li::before { content: counter(step); width: 34px; height: 34px; border-radius: 50%; border: 2px solid var(--ink); background: var(--paper); display: grid; place-items: center; font: 500 .9375rem/1 var(--font-num); position: relative; z-index: 1; }
.steps > li > * { padding-top: var(--space-2xs); }
.steps strong { display: block; }
.warn { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--space-2xs) var(--space-md); max-width: 44rem; padding: var(--space-lg); border: 1px solid var(--ink); background: var(--sheet); }
.warn svg { width: 32px; height: 32px; color: var(--clay); }
.warn h3 { margin-bottom: var(--space-2xs); }
.guide-grid { max-width: 48rem; border-top: 1px solid var(--ink); }
.guide-grid ul { padding-left: 1.1em; margin: var(--space-xs) 0 0; }
.guide-grid li { margin-bottom: var(--space-xs); }
.more { border-bottom: 1px solid var(--line); }
.more summary { display: flex; align-items: center; min-height: 56px; padding-block: var(--space-xs); cursor: pointer; list-style: none; }
.more summary::-webkit-details-marker { display: none; }
.more summary h3 { margin: 0; }
.more > :not(summary) { margin-left: 20px; }
.more[open] { padding-bottom: var(--space-lg); }
.zones { display: grid; gap: var(--space-sm); margin: var(--space-md) 0 var(--space-sm); max-width: 24rem; }
.zone-row { display: grid; gap: var(--space-2xs); padding: var(--space-2xs); background: var(--face); color: var(--white); font: 600 15px var(--font-label); border-radius: 8px; }
.zone-row.two { grid-template-columns: 1fr 1fr; }
.zone-row.three { grid-template-columns: 1fr 1fr 1fr; }
.zone-row div { border: 1px dashed color-mix(in srgb, var(--white) 35%, transparent); border-radius: 6px; padding: var(--space-sm) var(--space-xs); text-align: center; }
.zone-row .c { color: var(--carbs-on-dark); }
.zone-row .i { color: var(--insulin-on-dark); }
.zone-caption { font-size: var(--text-sm); color: var(--muted); max-width: 60ch; }
.trouble dl { margin: 0; border-top: 1px solid var(--ink); }
.trouble-row { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--space-xs) var(--space-xl); padding-block: var(--space-md); border-bottom: 1px solid var(--line); }
.trouble dt { font-weight: 600; }
.trouble dd { margin: 0; color: var(--muted); max-width: 40rem; }
.trouble-foot { max-width: 44rem; }
.scale { display: grid; gap: var(--space-xs); max-width: 36rem; }
.scale-bar { display: grid; grid-template-columns: 10fr 5fr 5fr; height: 10px; border: 1px solid var(--ink); }
.scale-bar span:nth-child(1) { background: var(--ink); }
.scale-bar span:nth-child(2) { background: repeating-linear-gradient(90deg, var(--ink) 0 2px, transparent 2px 6px); }
.scale-marks { display: grid; grid-template-columns: 10fr 5fr 5fr; font: 500 var(--text-xs) var(--font-num); color: var(--ink); }
.scale-marks span { display: grid; gap: var(--space-3xs); }
.scale-marks small { font: 400 var(--text-xs)/1.35 var(--font-body); color: var(--muted); }

/* Policies in dialogs; the links still go to the pages without JavaScript */
dialog.policy { width: calc(100% - 32px); max-width: 44rem; max-height: min(86vh, 900px); padding: 0; border: 1px solid var(--ink); background: var(--sheet); color: var(--ink); box-shadow: 0 8px 20px -6px color-mix(in srgb, var(--ink) 40%, transparent); overflow: hidden; }
dialog.policy[open] { display: flex; flex-direction: column; }
dialog.policy::backdrop { background: color-mix(in srgb, var(--face) 55%, transparent); }
html:has(dialog.policy[open]) { overflow: clip; }
.policy-head { display: flex; align-items: center; justify-content: space-between; gap: var(--space-md); padding: var(--space-lg) var(--space-lg) 0; }
.policy-head h2 { margin: 0; font-size: var(--text-title); }
.policy-close { flex: none; display: grid; place-items: center; width: 44px; height: 44px; border: 1px solid var(--ink); background: transparent; color: var(--ink); cursor: pointer; }
.policy-close:hover { background: var(--paper); }
.policy-close svg { width: 18px; height: 18px; }
.policy-updated { margin: var(--space-2xs) var(--space-lg) 0; font: 500 var(--text-xs) var(--font-num); color: var(--muted); }
.policy-body { overflow-y: auto; padding: var(--space-md) var(--space-lg) var(--space-xl); overscroll-behavior: contain; }
.policy-body > div { display: flex; flex-direction: column; gap: var(--space-sm); }
.policy-body h3 { font-size: 1.25rem; margin: var(--space-sm) 0 0; }
.policy-body p, .policy-body ul { margin: 0; max-width: 38rem; }
.policy-body ul { padding-left: 1.2em; display: grid; gap: var(--space-xs); }
.policy-body .lead { font-size: 1.0625rem; margin: 0; }
.policy-body .data { margin: 0; border-top: 1px solid var(--ink); }
.policy-body .row { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--space-2xs) var(--space-md); padding: var(--space-sm) 0; border-bottom: 1px solid var(--line); }
.policy-body .row dd { margin: 0; color: var(--muted); }
.policy-body .notice { padding: var(--space-sm) var(--space-md); border: 1px solid var(--ink); background: var(--paper); }
.policy-body .contact { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-sm); }
.policy-body .email { font-weight: 600; }

/* The one authored moment: the route draws itself across the map */
@media (prefers-reduced-motion: no-preference) {
  .route .trail { animation: draw 2.4s var(--ease-out) .3s both; }
  .route .peak, .route text { animation: appear .5s var(--ease-out) 2.2s both; }
}
@keyframes draw { from { stroke-dashoffset: var(--len); } }
@keyframes appear { from { opacity: 0; } }

/* Wider screens add columns; the base above is the phone */
@media (min-width: 561px) {
  .warn { grid-template-columns: 32px minmax(0, 1fr); }
  .warn svg { grid-row: 1 / span 3; }
  .policy-body .row { grid-template-columns: minmax(0, 1fr) minmax(0, 1.2fr); }
  .policy-head { padding-inline: var(--space-xl); }
  .policy-body { padding-inline: var(--space-xl); }
  .policy-updated { margin-inline: var(--space-xl); }
}
@media (min-width: 641px) {
  .jump .full { display: inline; }
  .jump .short { display: none; }
}
@media (min-width: 761px) {
  .chain { flex-direction: row; }
  .chain li { padding: calc(var(--space-lg) + var(--space-xs)) var(--space-md) 0 0; }
  .chain li::before { top: 6px; }
  .chain li.app::before { top: 4px; }
  .chain li:not(:last-child)::after { top: 11.5px; bottom: auto; left: 13px; right: 0; width: auto; height: 3px; }
  .chain li.slow:not(:last-child)::after { height: 2px; top: 12px; left: 13px; width: auto; background: repeating-linear-gradient(90deg, var(--ink) 0 7px, transparent 7px 12px); }
  .plot .gap-label { display: block; }
  .trouble-row { grid-template-columns: minmax(0, 20rem) minmax(0, 1fr); }
  .feature { grid-template-columns: 24px minmax(0, 14rem) minmax(0, 1fr); }
  .feature p { grid-column: 3; margin-top: 0; }
  .watch { width: 190px; }
  .glance .name { font-size: 13px; }
  .glance .value { font-size: 54px; }
  .glance .arrow { width: 32px; height: 32px; }
  .glance .age { font-size: 14px; }
}
@media (min-width: 861px) {
  .mini { display: none; }
  .session-head { flex-wrap: nowrap; }
  .session-head .title { flex-basis: auto; }
  .session-head .clock { order: 0; font-size: 1.375rem; }
}
@media (min-width: 1024px) {
  .hero { min-height: min(calc(100svh - var(--nav-h) - var(--space-2xl)), 820px); display: grid; align-items: center; }
  .hero-field { position: absolute; inset: 0; height: auto; border-block: 0; }
  .hero-inner { display: grid; grid-template-columns: repeat(12, minmax(0, 1fr)); column-gap: var(--gap-columns); padding-block: var(--space-2xl); }
  .logo { width: 88px; }
  .hero h1 { font-size: clamp(2.75rem, 1.9vw + 1.4rem, 3.75rem); }
  .hero-copy { grid-column: 7 / -1; padding: var(--space-xl); background: var(--sheet); box-shadow: 0 24px 48px -28px color-mix(in srgb, var(--ink) 35%, transparent); }
  .hero-field .watch-stage { right: auto; bottom: auto; top: 56%; left: max(var(--gutter), calc(40% - 290px)); transform: translateY(-50%); }
  .watch { width: 240px; }
  .glance .name { font-size: 14px; }
  .glance .value { font-size: 72px; }
  .glance .arrow { width: 40px; height: 40px; }
  .glance .age { font-size: 16px; }
  .ride { padding-top: var(--space-xl); }
  .qa { grid-template-columns: repeat(12, minmax(0, 1fr)); }
  .qa > h2 { grid-column: 1 / span 5; }
  .qa > .answer { grid-column: 6 / -1; }
  .qa > .wide { grid-column: 1 / -1; }
  .paths { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); column-gap: var(--space-2xl); }
  .app-show > .answer { grid-column: 1 / span 5; }
  .app-show > .devices { grid-column: 7 / -1; grid-row: 1 / span 2; }
  .compat-grid { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); gap: var(--space-2xl); }
  .close > .answer { grid-column: 1 / span 6; }
  .close > .last-screen { grid-column: 8 / -1; grid-row: 1 / span 2; }
  /* The path: a dashed clay trail down the left margin, a waypoint at each question */
  .qa { position: relative; }
  .qa::before { content: ""; position: absolute; top: 0; bottom: 0; left: calc(var(--gutter) / 2 - 1px); width: 2px; background: repeating-linear-gradient(180deg, var(--clay) 0 9px, transparent 9px 16px); }
  #problemes::before { bottom: auto; height: calc(var(--section-gap-s) + .6em); }
  .qa > h2 { position: relative; }
  .qa > h2::before { content: ""; position: absolute; left: calc(var(--gutter) / -2 - 7.5px); top: .2em; width: 15px; height: 15px; border-radius: 50%; border: 2.5px solid var(--ink); background: var(--paper); }
  .band .qa > h2::before { background: var(--band-paper); }
  #guia { grid-template-columns: repeat(12, minmax(0, 1fr)); column-gap: var(--gap-columns); align-items: start; }
  #guia > h2, #guia > #os-pick { grid-column: 1 / -1; }
  #guia > .steps { grid-column: 1 / span 6; grid-row: 3 / span 2; }
  #guia > .warn { grid-column: 8 / -1; grid-row: 3; }
  #guia > .guide-grid { grid-column: 8 / -1; grid-row: 4; }
  .letter { grid-template-columns: repeat(12, minmax(0, 1fr)); }
  .letter > * { grid-column: 1 / span 8; }
  .colophon { grid-column: 1 / -1; }
}
""".replace("__LOGO__", LOGO)

HEAD = f"""<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Glycosport</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500&family=IBM+Plex+Sans:wght@400;500;600&family=IBM+Plex+Sans+Condensed:wght@600;700&display=swap">
<link rel="stylesheet" href="css/tokens.css">
<link rel="stylesheet" href="css/base.css">
<link rel="stylesheet" href="css/site.css">
"""


def nav(link_href, link_text):
    """The nav: the mark home at one edge; one link and the languages at the other.
    @L@ becomes the page's language; the languages are filled in per page."""
    return f"""<header class="nav container">
    <a class="logo-link" href="@L@.html"><span class="logo" role="img" aria-label="Glycosport"></span></a>
    <nav class="nav-links" aria-label="Glycosport">
      <a href="{link_href}">{link_text}</a>
      <div class="langs" role="group" aria-label="Idioma"></div>
    </nav>
  </header>"""


FOOTER = f"""<footer class="letter container">
    <div class="sign">
      {t("Si el proves, m'agradarà saber com et va en les teves activitats. Escriu-me: " + MAIL + ".",
         "Si lo pruebas, me gustará saber cómo te va en tus actividades. Escríbeme: " + MAIL + ".",
         "If you try it, I'd love to hear how it goes in your activities. Write to me: " + MAIL + ".", "p", "closing")}
      <button type="button" class="copy" data-copy="glycosport@yogaiabcn.org">{t("Copia l'adreça", "Copia la dirección", "Copy the address")}</button>
    </div>
    <div class="colophon">
      <a href="privacy-policy.html">{t("Política de privadesa", "Política de privacidad", "Privacy policy")}</a>
      <a href="cookies.html">{t("Política de cookies", "Política de cookies", "Cookie policy")}</a>
      <a href="terms.html" hreflang="en">{t("Condicions del servei (en anglès)", "Condiciones del servicio (en inglés)", "Terms of Service")}</a>
      <span>{t("MiniMed, CareLink, FreeStyle Libre, LibreLinkUp, Dexcom i Garmin són marques dels seus propietaris. Glycosport no hi està afiliat.",
               "MiniMed, CareLink, FreeStyle Libre, LibreLinkUp, Dexcom y Garmin son marcas de sus propietarios. Glycosport no está afiliado a ellos.",
               "MiniMed, CareLink, FreeStyle Libre, LibreLinkUp, Dexcom and Garmin are trademarks of their owners. Glycosport is not affiliated with them.")}</span>
      <span>{t("Dades d'altitud AWS Terrain Tiles (SRTM, NASA).", "Datos de altitud AWS Terrain Tiles (SRTM, NASA).", "Elevation data AWS Terrain Tiles (SRTM, NASA).")}</span>
    </div>
  </footer>
  <span class="sr-only" id="copy-status" aria-live="polite"></span>
  <span id="new-tab-note" hidden>{t("S’obre en una pestanya nova", "Se abre en una pestaña nueva", "Opens in a new tab")}</span>
  {policy_dialog("privacy", "privacy-policy.html", t("Política de privadesa", "Política de privacidad", "Privacy policy"), t("Darrera actualització: 26 d'octubre de 2026", "Última actualización: 26 de octubre de 2026", "Last updated: 26 October 2026"))}
  {policy_dialog("cookies", "cookies.html", t("Política de cookies", "Política de cookies", "Cookie policy"), t("Darrera actualització: 9 d'octubre de 2026", "Última actualización: 9 de octubre de 2026", "Last updated: 9 October 2026"))}"""

DISCLAIMER = f"""<div class="disclaimer">{t(
        "Glycosport és informatiu i només de lectura. No controla la bomba, no calcula dosis i no substitueix les alarmes de la bomba ni del sensor. La bomba, el sensor i les seves alarmes són sempre la referència.",
        "Glycosport es informativo y solo de lectura. No controla la bomba, no calcula dosis y no sustituye las alarmas de la bomba ni del sensor. La bomba, el sensor y sus alarmas son siempre la referencia.",
        "Glycosport is informational and read only. It does not control the pump, calculate doses or replace pump or sensor alarms. The pump, the sensor and their alarms are always the reference.", "p")}</div>"""

GUIDE_LINK = t("Guia d'ús", "Guía de uso", "How to use it")
WATCHES_LINK = t("<span class='full'>Rellotges compatibles</span><span class='short'>Rellotges</span>", "<span class='full'>Relojes compatibles</span><span class='short'>Relojes</span>", "<span class='full'>Compatible watches</span><span class='short'>Watches</span>")
TROUBLE_LINK = t("<span class='full'>Si alguna cosa no va</span><span class='short'>Problemes</span>", "<span class='full'>Si algo no funciona</span><span class='short'>Problemas</span>", "<span class='full'>If something isn't working</span><span class='short'>Troubleshooting</span>")


def jump(*links):
    """The index strip: a ruled row of links that pins to the top once scrolled past."""
    cells = "".join(f'<a href="{href}">{label}</a>' for href, label in links)
    return f'<div class="jump-slot container"><nav class="jump" aria-label="@J@">{cells}</nav></div>'

# --- The landing page: the questions a careful athlete asks, one per screen -------------------
LANDING = f"""{nav("#guia", GUIDE_LINK)}

  <main>
    <section class="hero" aria-labelledby="hero-title">
      <div class="hero-inner container">
        <div class="hero-copy">
          {HERO_H1}
          {HERO_INTRO}
          {HERO_JOIN}
        </div>
      </div>
      <div class="hero-field">
        {{TOPO}}
        {{ROUTE}}
        {HERO_WATCH}
      </div>
    </section>

    <section class="ride container">
      {HERO_SESSION}
    </section>

    {jump(("#rellotges", WATCHES_LINK), ("#guia", GUIDE_LINK), ("#problemes", TROUBLE_LINK))}

    <section class="qa container" id="com-funciona">
      <h2>{t("Com arriba la glucosa al rellotge?", "¿Cómo llega la glucosa al reloj?", "How does glucose reach the watch?")}</h2>
      <div class="answer">
        {t("Glycosport només llegeix. Agafa la dada que ja publiquen MiniMed Mobile, LibreLinkUp o Dexcom Share i la passa al rellotge a través de Garmin Connect.",
           "Glycosport solo lee. Toma el dato que ya publican MiniMed Mobile, LibreLinkUp o Dexcom Share y lo pasa al reloj a través de Garmin Connect.",
           "Glycosport only reads. It takes what MiniMed Mobile, LibreLinkUp or Dexcom Share already publish and passes it to the watch through Garmin Connect.", "p", "lead")}
      </div>
      <div class="paths wide">
        <div class="path">
          <h3>{t("Medtronic a l'iPhone", "Medtronic en el iPhone", "Medtronic on iPhone")}</h3>
          <ol class="chain">
            <li>{t("Bomba", "Bomba", "Pump")}<small>Medtronic</small></li>
            <li class="slow">MiniMed Mobile<small>{t("cada 5 min", "cada 5 min", "every 5 min")}</small></li>
            <li>CareLink<small>{t("uns 6 min de retard", "unos 6 min de retraso", "about 6 min behind")}</small></li>
            <li class="app">Glycosport<small>iPhone</small></li>
            <li>Garmin Connect</li>
            <li>{t("Rellotge", "Reloj", "Watch")}</li>
          </ol>
          {t("CareLink, el núvol de Medtronic, rep cada lectura uns 6 minuts després que la bomba la mesuri. Per això és normal que el rellotge mostri una lectura de 5 a 11 minuts i que MiniMed Mobile vagi un valor per davant. Si la glucosa baixa ràpid, per exemple en un esforç intens, fes cas de l'alarma de la bomba: el rellotge pot anar uns minuts enrere.",
             "CareLink, la nube de Medtronic, recibe cada lectura unos 6 minutos después de que la bomba la mida. Por eso es normal que el reloj muestre una lectura de 5 a 11 minutos y que MiniMed Mobile vaya un valor por delante. Si la glucosa baja rápido, por ejemplo en un esfuerzo intenso, haz caso de la alarma de la bomba: el reloj puede ir unos minutos por detrás.",
             "CareLink, Medtronic's cloud, receives each reading about 6 minutes after the pump takes it, so a 5 to 11 minute old reading on the watch is normal, and MiniMed Mobile will be one value ahead. If glucose is dropping fast, say during a hard effort, go by the pump's alarm: the watch can be a few minutes behind.", "p")}
        </div>
        <div class="path">
          <h3>{t("Medtronic a Android", "Medtronic en Android", "Medtronic on Android")}</h3>
          <ol class="chain">
            <li>{t("Bomba", "Bomba", "Pump")}<small>Medtronic</small></li>
            <li>MiniMed Mobile<small>{t("notificació", "notificación", "notification")}</small></li>
            <li class="app">Glycosport<small>Android</small></li>
            <li>Garmin Connect</li>
            <li>{t("Rellotge", "Reloj", "Watch")}</li>
          </ol>
          {t("Glycosport llegeix la notificació de MiniMed Mobile al mateix telèfon, sense passar per CareLink, i la lectura arriba al rellotge gairebé al moment. La notificació només porta glucosa i tendència.",
             "Glycosport lee la notificación de MiniMed Mobile en el mismo teléfono, sin pasar por CareLink, y la lectura llega al reloj casi al momento. La notificación solo trae glucosa y tendencia.",
             "Glycosport reads the MiniMed Mobile notification on the same phone, without CareLink, so the reading reaches the watch almost at once. The notification only carries glucose and trend.", "p")}
        </div>
        <div class="path">
          <h3>{t("FreeStyle Libre, a l'iPhone i Android", "FreeStyle Libre, en iPhone y Android", "FreeStyle Libre on iPhone and Android")}</h3>
          <ol class="chain">
            <li>Sensor<small>FreeStyle Libre</small></li>
            <li>{t("App del sensor", "App del sensor", "Sensor app")}<small>{t("al telèfon de qui el porta", "en el teléfono de quien lo lleva", "on the wearer's phone")}</small></li>
            <li>LibreLinkUp<small>{t("núvol de seguidors d'Abbott", "nube de seguidores de Abbott", "Abbott's follower cloud")}</small></li>
            <li class="app">Glycosport<small>iPhone {t("o", "o", "or")} Android</small></li>
            <li>Garmin Connect</li>
            <li>{t("Rellotge", "Reloj", "Watch")}</li>
          </ol>
          {t("Glycosport llegeix LibreLinkUp amb un compte de seguidor, i la lectura arriba al rellotge amb uns minuts de retard: fes cas de les alarmes del sensor. Connexió no oficial: pot deixar de funcionar si el fabricant la canvia, i llavors Glycosport ho diu clarament. Encara no l’he provada amb comptes reals.",
             "Glycosport lee LibreLinkUp con una cuenta de seguidor, y la lectura llega al reloj con unos minutos de retraso: haz caso de las alarmas del sensor. Conexión no oficial: puede dejar de funcionar si el fabricante la cambia, y entonces Glycosport lo dice claramente. Todavía no la he probado con cuentas reales.",
             "Glycosport reads LibreLinkUp with a follower account, so the reading reaches the watch a few minutes late: go by the sensor's alarms. Unofficial connection: it can stop working if the maker changes it, and Glycosport then says so clearly. I haven't tested it with real accounts yet.", "p")}
        </div>
        <div class="path">
          <h3>{t("Dexcom, a l'iPhone i Android", "Dexcom, en iPhone y Android", "Dexcom on iPhone and Android")}</h3>
          <ol class="chain">
            <li>Sensor<small>Dexcom</small></li>
            <li>{t("App Dexcom", "App Dexcom", "Dexcom app")}<small>{t("amb Compartir activat", "con Compartir activado", "with Share turned on")}</small></li>
            <li>Dexcom Share<small>{t("núvol de Dexcom", "nube de Dexcom", "Dexcom's cloud")}</small></li>
            <li class="app">Glycosport<small>iPhone {t("o", "o", "or")} Android</small></li>
            <li>Garmin Connect</li>
            <li>{t("Rellotge", "Reloj", "Watch")}</li>
          </ol>
          {t("Glycosport llegeix Dexcom Share amb el compte de la persona que porta el sensor, que ha de tenir almenys un seguidor a Compartir. La lectura arriba al rellotge amb uns minuts de retard: fes cas de les alarmes del sensor. Connexió no oficial: pot deixar de funcionar si el fabricant la canvia, i llavors Glycosport ho diu clarament. Encara no l’he provada amb comptes reals.",
             "Glycosport lee Dexcom Share con la cuenta de la persona que lleva el sensor, que tiene que tener al menos un seguidor en Compartir. La lectura llega al reloj con unos minutos de retraso: haz caso de las alarmas del sensor. Conexión no oficial: puede dejar de funcionar si el fabricante la cambia, y entonces Glycosport lo dice claramente. Todavía no la he probado con cuentas reales.",
             "Glycosport reads Dexcom Share with the account of the person wearing the sensor, who needs at least one follower in Share. The reading reaches the watch a few minutes late: go by the sensor's alarms. Unofficial connection: it can stop working if the maker changes it, and Glycosport then says so clearly. I haven't tested it with real accounts yet.", "p")}
        </div>
      </div>
    </section>

    <section class="qa container" id="caracteristiques">
      <h2>{t("Què fa, exactament?", "¿Qué hace, exactamente?", "What does it do, exactly?")}</h2>
      <div class="answer">
        {t("Per mirar-la d'un cop d'ull mentre sues i repassar-la amb calma a casa. En català, castellà i anglès, amb la glucosa en mg/dL o mmol/L.",
           "Para mirarla de un vistazo mientras sudas y repasarla con calma en casa. En catalán, castellano e inglés, con la glucosa en mg/dL o mmol/L.",
           "A glance while you sweat, a proper look once you're home. In Catalan, Spanish and English, with glucose in mg/dL or mmol/L.", "p", "lead")}
        {HERO_AFTER}
        {HERO_SUB}
      </div>
      <div class="features wide">
        <div class="feature">{msym(MS_TRAIL, "ficon")}<h3>Data Field</h3>{t(
          "La glucosa, la tendència i l'antiguitat dins la pantalla de l'activitat, renovades cada 2 minuts, amb l'objectiu temporal de la bomba si està actiu. Anota hidrats i insulina amb dos tocs sense aturar-te: si el telèfon no és a prop, el rellotge ho guarda i ho envia després.",
          "La glucosa, la tendencia y la antigüedad dentro de la pantalla de la actividad, renovadas cada 2 minutos, con el objetivo temporal de la bomba si está activo. Anota hidratos e insulina con dos toques sin parar: si el teléfono no está cerca, el reloj lo guarda y lo envía después.",
          "Glucose, trend and age inside your activity screen, refreshed every 2 minutes, plus the pump's temporary target when it is on. Log carbs and insulin in two taps without stopping: if the phone is out of reach, the watch keeps the entry and sends it later.", "p")}</div>
        <div class="feature">{msym(MS_WATCH, "ficon")}<h3>Glance</h3>{t(
          "Consulta ràpida des de l'esfera, sense començar cap activitat. Cada cop que l'obres demana la lectura al telèfon. Toca'l per veure glucosa, mètriques, bomba i sensor.",
          "Consulta rápida desde la esfera, sin empezar ninguna actividad. Cada vez que lo abres pide la lectura al teléfono. Tócalo para ver glucosa, métricas, bomba y sensor.",
          "A quick look from the watch face, no activity needed. Each time you open it, it asks the phone for the reading. Tap it for glucose, metrics, pump and sensor.", "p")}</div>
        <div class="feature">{msym(MS_PROFILE, "ficon")}<h3>{t("Sessions", "Sesiones", "Sessions")}</h3>{t(
          "Cada activitat queda desada amb freqüència cardíaca, ritme, desnivell i glucosa, la resposta fins a una hora després i les anotacions. Pots comparar fins a 3 sessions.",
          "Cada actividad queda guardada con frecuencia cardiaca, ritmo, desnivel y glucosa, la respuesta hasta una hora después y las anotaciones. Puedes comparar hasta 3 sesiones.",
          "Every activity is stored with heart rate, pace, elevation and glucose, the response up to an hour later, and your entries. Compare up to 3 sessions.", "p")}</div>
        <div class="feature">{msym(MS_HUT, "ficon")}<h3>{t("Les teves dades, al teu telèfon", "Tus datos, en tu teléfono", "Your data stays on your phone")}</h3>{t(
          "Glycosport no té cap servidor: les teves dades no passen per mi. A l'iPhone, inicies sessió a CareLink a la pàgina de Medtronic: Glycosport no veu la contrasenya i només desa al Clauer el permís d'accés. Amb LibreLinkUp o Dexcom Share, l'usuari i la contrasenya queden xifrats al telèfon i només s'envien a Abbott o a Dexcom. Pots exportar les sessions en JSON o CSV, importar-les en un altre telèfon i, a l'iPhone, desar-ho a Apple Salut.",
          "Glycosport no tiene ningún servidor: tus datos no pasan por mí. En el iPhone, inicias sesión en CareLink en la página de Medtronic: Glycosport no ve la contraseña y solo guarda en el Llavero el permiso de acceso. Con LibreLinkUp o Dexcom Share, el usuario y la contraseña quedan cifrados en el teléfono y solo se envían a Abbott o a Dexcom. Puedes exportar las sesiones en JSON o CSV, importarlas en otro teléfono y, en el iPhone, guardarlo en Apple Salud.",
          "Glycosport has no server: your data never passes through me. On iPhone, you sign in to CareLink on Medtronic's page: Glycosport never sees your password and keeps only the access permission in the Keychain. With LibreLinkUp or Dexcom Share, the username and password stay encrypted on the phone and go only to Abbott or Dexcom. Export sessions as JSON or CSV, import them on another phone and, on iPhone, save to Apple Health.", "p")}</div>
      </div>
    </section>

    <section class="qa container app-show" id="app" data-platform="ios">
      <h2 id="app-title">{t("I al telèfon, què hi veig?", "¿Y en el teléfono, qué veo?", "And on the phone, what do I see?")}</h2>
      <div class="answer">
        {t("Toca Ara, Sessions o Ajustos i desplaça la pantalla. A Sessions, obre la sortida.",
           "Toca Ahora, Sesiones o Ajustes y desplaza la pantalla. En Sesiones, abre la salida.",
           "Tap Now, Sessions or Settings and scroll the screen. In Sessions, open the workout.", "p", "lead")}
        <div class="os-pick app-pick" role="group" aria-labelledby="app-title">
          <button type="button" data-platform="ios" aria-pressed="true">iPhone</button>
          <button type="button" data-platform="android" aria-pressed="false">Android</button>
        </div>
        {t("Captures de l'app amb dades de demostració.", "Capturas de la app con datos de demostración.", "App screens with demo data.", "p", "app-note")}
      </div>
      <div class="devices">
        {phone("ios")}
        {phone("android")}
      </div>
    </section>

    <div class="band">
      <section class="qa container" id="compatibilitat">
        <h2>{t("Funciona amb la meva bomba, el meu sensor i el meu rellotge?", "¿Funciona con mi bomba, mi sensor y mi reloj?", "Does it work with my pump, my sensor and my watch?")}</h2>
        <div class="answer">{HERO_NOTE}</div>
        <div class="compat-grid wide">
          <ul class="need">
            <li><strong>{t("Una d'aquestes fonts de glucosa", "Una de estas fuentes de glucosa", "One of these glucose sources")}</strong><span class="sub">{t("<span class='os-line'><b>Medtronic:</b> bomba amb MiniMed Mobile, provat amb la MiniMed 780G. A l'iPhone, un compte de CareLink on MiniMed Mobile pugi les dades; a Android, MiniMed Mobile al mateix telèfon.</span><span class='os-line'><b>FreeStyle Libre:</b> un compte de seguidor de LibreLinkUp; la persona amb el sensor t'hi ha de convidar.</span><span class='os-line'><b>Dexcom:</b> el compte de l'app Dexcom de la persona amb el sensor, amb almenys un seguidor a Compartir.</span>",
                      "<span class='os-line'><b>Medtronic:</b> bomba con MiniMed Mobile, probado con la MiniMed 780G. En el iPhone, una cuenta de CareLink donde MiniMed Mobile suba los datos; en Android, MiniMed Mobile en el mismo teléfono.</span><span class='os-line'><b>FreeStyle Libre:</b> una cuenta de seguidor de LibreLinkUp; la persona con el sensor te tiene que invitar.</span><span class='os-line'><b>Dexcom:</b> la cuenta de la app Dexcom de la persona con el sensor, con al menos un seguidor en Compartir.</span>",
                      "<span class='os-line'><b>Medtronic:</b> a pump with MiniMed Mobile, tested with the MiniMed 780G. On iPhone, a CareLink account that MiniMed Mobile uploads to; on Android, MiniMed Mobile on the same phone.</span><span class='os-line'><b>FreeStyle Libre:</b> a LibreLinkUp follower account; the person with the sensor must invite you.</span><span class='os-line'><b>Dexcom:</b> the Dexcom app account of the person with the sensor, with at least one follower in Share.</span>")}</span></li>
            <li><strong>{t("Un telèfon: iPhone o Android", "Un teléfono: iPhone o Android", "One phone: iPhone or Android")}</strong><span class="sub">{t("<span class='os-line'><b>iPhone:</b> iOS 18.2 o posterior; a l'iPhone Duo, plegat i desplegat.</span><span class='os-line'><b>Android:</b> 8.0 o posterior.</span>",
                      "<span class='os-line'><b>iPhone:</b> iOS 18.2 o posterior; en el iPhone Duo, plegado y desplegado.</span><span class='os-line'><b>Android:</b> 8.0 o posterior.</span>",
                      "<span class='os-line'><b>iPhone:</b> iOS 18.2 or later; on iPhone Duo, folded and unfolded.</span><span class='os-line'><b>Android:</b> 8.0 or later.</span>")}</span></li>
            <li><strong>Garmin Connect</strong><span class="sub">{t("al telèfon, amb el rellotge aparellat", "en el teléfono, con el reloj emparejado", "on the phone, with your watch paired")}</span></li>
          </ul>
          <div class="watches" id="rellotges">
            <h3>{t("Rellotges i Edge Garmin compatibles", "Relojes y Edge Garmin compatibles", "Compatible Garmin watches and Edge")}</h3>
            {t("El Glance i el Data Field funcionen en aquests 36 models.", "El Glance y el Data Field funcionan en estos 36 modelos.", "The Glance and the Data Field run on these 36 models.", "p")}
            <details class="models">
              <summary>{t("Veure els 36 models", "Ver los 36 modelos", "See the 36 models")} <span>Enduro, fēnix, epix, Forerunner, Instinct 3 AMOLED, Venu 3</span></summary>
              <div class="families">{watch_list()}</div>
            </details>
            {t("El Data Field també funciona en 14 ciclocomputadors Edge. Als Edge 530, 540 i 550, sense pantalla tàctil, mostra la glucosa però no s'hi poden registrar hidrats ni insulina.",
               "El Data Field también funciona en 14 ciclocomputadores Edge. En los Edge 530, 540 y 550, sin pantalla táctil, muestra la glucosa pero no se pueden registrar hidratos ni insulina.",
               "The Data Field also runs on 14 Edge bike computers. On the Edge 530, 540 and 550, which have no touchscreen, it shows glucose but carbs and insulin can't be logged.", "p")}
            <details class="models">
              <summary>{t("Veure els 14 Edge", "Ver los 14 Edge", "See the 14 Edge models")} <span>Edge 530–1060, Explore 2, MTB</span></summary>
              <div class="families">{watch_list(EDGES)}</div>
            </details>
            {t("Previst: rellotges Suunto i COROS. Estic mirant si s'hi pot fer l'equivalent del Glance i del Data Field.",
               "Previsto: relojes Suunto y COROS. Estoy mirando si se puede hacer el equivalente del Glance y del Data Field.",
               "Planned: Suunto and COROS watches. I'm looking into whether an equivalent of the Glance and Data Field is possible.", "p", "planned")}
          </div>
        </div>
      </section>
    </div>

    <section class="qa container" id="seguretat">
      <h2>{t("És segur?", "¿Es seguro?", "Is it safe?")}</h2>
      <div class="answer">
        {HERO_STATEMENT}
        {HERO_TRUST}
        {DISCLAIMER}
      </div>
    </section>

    <section class="qa container close" id="descarrega">
      <h2>{t("On la trobo?", "¿Dónde la encuentro?", "Where do I get it?")}</h2>
      <div class="answer">
        {HERO_JOIN}
        {t("Per configurar-la pas a pas, llegeix la <a href='#guia'>guia d'ús</a>.",
           "Para configurarla paso a paso, lee la <a href='#guia'>guía de uso</a>.",
           "To set it up step by step, read <a href='#guia'>how to use it</a>.", "p")}
      </div>
      <figure class="last-screen">{screen_imgs("ios", "sessions")}</figure>
    </section>

    <section class="qa container" id="guia">
      <h2>{t("Primera configuració, en sis passos", "Primera configuración, en seis pasos", "First-time setup, in six steps")}</h2>
      <div class="os-pick" id="os-pick" role="group" aria-labelledby="os-label" hidden>
        <span id="os-label">{t("El teu telèfon:", "Tu teléfono:", "Your phone:")}</span>
        <button type="button" data-os="ios" aria-pressed="false">iPhone</button>
        <button type="button" data-os="android" aria-pressed="false">Android</button>
        <button type="button" data-os="" aria-pressed="true">{t("Tots dos", "Los dos", "Both")}</button>
      </div>
      <ol class="steps">
        <li><div>{t("<strong>Instal·la l'app Glycosport</strong> des de l’" + APPSTORE_LINK + " (iPhone) o " + PLAY_LINK + " (Android).",
                    "<strong>Instala la app Glycosport</strong> desde la " + APPSTORE_LINK + " (iPhone) o " + PLAY_LINK + " (Android).",
                    "<strong>Install the Glycosport app</strong> from the " + APPSTORE_LINK + " (iPhone) or " + PLAY_LINK + " (Android).")}</div></li>
        <li><div>{t("<strong>Aparella el rellotge a Garmin Connect.</strong>", "<strong>Empareja el reloj en Garmin Connect.</strong>", "<strong>Pair your watch in Garmin Connect.</strong>")}</div></li>
        <li><div>{t("<strong>Instal·la el " + GLANCE_LINK + " i el " + DATAFIELD_LINK + "</strong> des de la botiga Connect IQ (a l'app Connect IQ o a Garmin Connect). Després afegeix el Data Field a una pantalla de dades de l'activitat que facis servir.",
                    "<strong>Instala el " + GLANCE_LINK + " y el " + DATAFIELD_LINK + "</strong> desde la tienda Connect IQ (en la app Connect IQ o en Garmin Connect). Después añade el Data Field a una pantalla de datos de la actividad que uses.",
                    "<strong>Install the " + GLANCE_LINK + " and the " + DATAFIELD_LINK + "</strong> from the Connect IQ store (in the Connect IQ app or Garmin Connect). Then add the Data Field to a data screen of the activity you use.")}</div></li>
        <li><div>{t("<strong>Connecta la font de dades.</strong><span class='os-line os-ios'><b>iPhone:</b> Ajustos → Font de la glucosa: tria CareLink, LibreLinkUp o Dexcom Share i connecta el compte.</span><span class='os-line os-android'><b>Android:</b> Ajustos → Font de dades → Font de la glucosa. Amb MiniMed Mobile, dona l'accés a les notificacions; amb LibreLinkUp o Dexcom Share, connecta el compte. En alguns mòbils cal excloure Glycosport de l'optimització de bateria.</span>",
                    "<strong>Conecta la fuente de datos.</strong><span class='os-line os-ios'><b>iPhone:</b> Ajustes → Fuente de la glucosa: elige CareLink, LibreLinkUp o Dexcom Share y conecta la cuenta.</span><span class='os-line os-android'><b>Android:</b> Ajustes → Fuente de datos → Fuente de la glucosa. Con MiniMed Mobile, da el acceso a las notificaciones; con LibreLinkUp o Dexcom Share, conecta la cuenta. En algunos móviles hay que excluir Glycosport de la optimización de batería.</span>",
                    "<strong>Connect the data source.</strong><span class='os-line os-ios'><b>iPhone:</b> Settings → Glucose source: choose CareLink, LibreLinkUp or Dexcom Share and connect the account.</span><span class='os-line os-android'><b>Android:</b> Settings → Data source → Glucose source. With MiniMed Mobile, grant notification access; with LibreLinkUp or Dexcom Share, connect the account. Some phones need Glycosport excluded from battery optimisation.</span>")}</div></li>
        <li><div>{t("<strong>Tria el rellotge.</strong><span class='os-line os-ios'><b>iPhone:</b> Ajustos → Garmin → Aparellar o canviar rellotge.</span><span class='os-line os-android'><b>Android:</b> es fa servir el de Garmin Connect.</span>",
                    "<strong>Elige el reloj.</strong><span class='os-line os-ios'><b>iPhone:</b> Ajustes → Garmin → Emparejar o cambiar reloj.</span><span class='os-line os-android'><b>Android:</b> se usa el de Garmin Connect.</span>",
                    "<strong>Choose your watch.</strong><span class='os-line os-ios'><b>iPhone:</b> Settings → Garmin → Pair or change watch.</span><span class='os-line os-android'><b>Android:</b> it uses the one in Garmin Connect.</span>")}</div></li>
        <li><div>{t("<strong>Revisa unitats i franja objectiu</strong> a Ajustos.", "<strong>Revisa unidades y rango objetivo</strong> en Ajustes.", "<strong>Check units and target range</strong> in Settings.")}</div></li>
      </ol>

      <div class="warn os-ios">
        {icon(NO_CLOSE)}
        <h3>{t("A l'iPhone, no tanquis Glycosport", "En el iPhone, no cierres Glycosport", "On iPhone, don't close Glycosport")}</h3>
        {t("Si el tanques lliscant-lo cap amunt al selector d'apps, iOS no deixa que el rellotge el torni a obrir i el rellotge deixa de rebre glucosa fins que tu obris l'app. Pots sortir-ne amb normalitat; només cal no tancar-lo del tot. Deixa també activada l'actualització en segon pla.",
           "Si lo cierras deslizándolo hacia arriba en el selector de apps, iOS no deja que el reloj lo vuelva a abrir y el reloj deja de recibir glucosa hasta que abras la app. Puedes salir de ella con normalidad; solo no la cierres del todo. Deja también activada la actualización en segundo plano.",
           "If you swipe it away in the app switcher, iOS won't let the watch reopen it, and the watch stops getting glucose until you open the app. Leaving it normally is fine; just don't close it completely. Keep Background App Refresh on as well.", "p")}
      </div>

      <div class="guide-grid">
        <details class="more">
          <summary><h3>Glance</h3></summary>
          {t("<ul><li>Obre'l des de l'esfera: demana la lectura al telèfon i mostra valor, tendència i «actualitzat fa X min».</li><li>Si surt un avís en groc o «--», mira " + P_LINK + "Si alguna cosa no va</a>.</li><li class='os-ios'>A l'iPhone, Ajustos → Garmin activa l'actualització automàtica cada 5, 10, 15 o 30 minuts.</li></ul>",
             "<ul><li>Ábrelo desde la esfera: pide la lectura al teléfono y muestra valor, tendencia y «actualizado hace X min».</li><li>Si sale un aviso en amarillo o «--», mira " + P_LINK + "Si algo no funciona</a>.</li><li class='os-ios'>En el iPhone, Ajustes → Garmin activa la actualización automática cada 5, 10, 15 o 30 minutos.</li></ul>",
             "<ul><li>Open it from the watch face: it asks the phone for the reading and shows value, trend and “updated X min ago”.</li><li>If you see a yellow warning or «--», see " + P_LINK + "If something isn't working</a>.</li><li class='os-ios'>On iPhone, Settings → Garmin turns on automatic updates every 5, 10, 15 or 30 minutes.</li></ul>", "div")}
        </details>
        <details class="more">
          <summary><h3>{t("Data Field: anotar CH o insulina", "Data Field: anotar HC o insulina", "Data Field: log carbs or insulin")}</h3></summary>
          {t("Afegeix-lo a una pantalla de dades de l'activitat. Per anotar:", "Añádelo a una pantalla de datos de la actividad. Para anotar:", "Add it to an activity data screen. To log an entry:", "p")}
          <div class="zones" aria-hidden="true">
            <div class="zone-row two"><div class="c">{t("CH", "HC", "Carbs")}</div><div class="i">{t("Insulina", "Insulina", "Insulin")}</div></div>
            <div class="zone-row three"><div>−</div><div>OK</div><div>+</div></div>
          </div>
          {t("Primer toc: meitat esquerra per a CH, dreta per a insulina. Després: terç esquerre resta, dret suma (5 g o 0,5 U) i el centre desa. Sense confirmar en 15 s, s'anul·la. Les quantitats inicials (10 g, 1 U) es canvien a la configuració del Data Field a Connect IQ.",
             "Primer toque: mitad izquierda para HC, derecha para insulina. Después: tercio izquierdo resta, derecho suma (5 g o 0,5 U) y el centro guarda. Sin confirmar en 15 s, se anula. Las cantidades iniciales (10 g, 1 U) se cambian en la configuración del Data Field en Connect IQ.",
             "First tap: left half for carbs, right half for insulin. Then: left third subtracts, right third adds (5 g or 0.5 U), centre saves. Unconfirmed after 15 s, it is cancelled. Starting amounts (10 g, 1 U) are set in the Data Field settings in Connect IQ.", "p", "zone-caption")}
        </details>
        <details class="more">
          <summary><h3>{t("Sessions", "Sesiones", "Sessions")}</h3></summary>
          {t("<ul><li>Cada activitat feta amb el Data Field apareix a la pestanya Sessions.</li><li>Les anotacions de CH (taronja) i insulina (violeta) surten com a línies a la gràfica.</li><li>Pots canviar el nom, afegir o esborrar anotacions i comparar sessions.</li></ul>",
             "<ul><li>Cada actividad hecha con el Data Field aparece en la pestaña Sesiones.</li><li>Las anotaciones de HC (naranja) e insulina (violeta) salen como líneas en la gráfica.</li><li>Puedes cambiar el nombre, añadir o borrar anotaciones y comparar sesiones.</li></ul>",
             "<ul><li>Every activity recorded with the Data Field shows up in the Sessions tab.</li><li>Carb (orange) and insulin (violet) entries appear as lines on the chart.</li><li>Rename, add or delete entries and compare sessions.</li></ul>", "div")}
        </details>
        <details class="more">
          <summary><h3>{t("Exportar i importar", "Exportar e importar", "Export and import")}</h3></summary>
          {t("<ul><li>Ajustos → Dades i exportació → Exportar sessions. Tria JSON complet (es pot tornar a importar) o CSV (per a fulls de càlcul).</li><li>Importar sessions (JSON) recupera una exportació, també d'un altre telèfon, sense duplicar res.</li><li>Els fitxers contenen glucosa i localització: comparteix-los només amb persones de confiança.</li></ul>",
             "<ul><li>Ajustes → Datos y exportación → Exportar sesiones. Elige JSON completo (se puede volver a importar) o CSV (para hojas de cálculo).</li><li>Importar sesiones (JSON) recupera una exportación, también de otro teléfono, sin duplicar nada.</li><li>Los archivos contienen glucosa y ubicación: compártelos solo con personas de confianza.</li></ul>",
             "<ul><li>Settings → Data and export → Export sessions. Choose full JSON (can be imported again) or CSV (for spreadsheets).</li><li>Import sessions (JSON) restores an export, also from another phone, without duplicates.</li><li>Files contain glucose and location: share them only with people you trust.</li></ul>", "div")}
        </details>
      </div>
    </section>

    <section class="qa container trouble" id="problemes">
      <h2>{t("Si alguna cosa no va", "Si algo no funciona", "If something isn't working")}</h2>
      <div class="answer wide">
      {t("Què veus i què fer.", "Qué ves y qué hacer.", "What you see and what to do.", "p", "lead")}
      <dl>
        <div class="trouble-row"><dt>{t('<span class="chip">--</span> al Glance o <span class="chip">Sense dades</span> al Data Field', '<span class="chip">--</span> en el Glance o <span class="chip">Sin datos</span> en el Data Field', '<span class="chip">--</span> on the Glance or <span class="chip">No data</span> on the Data Field')}</dt><dd>{t("No hi ha cap lectura de menys de 15 minuts, i el rellotge no en mostra una d'antiga. Mira si surt algun dels avisos d'aquí sota; si no, obre Glycosport al telèfon.", 'No hay ninguna lectura de menos de 15 minutos, y el reloj no muestra una antigua. Mira si sale alguno de los avisos de aquí abajo; si no, abre Glycosport en el teléfono.', "There is no reading newer than 15 minutes, and the watch won't show an old one. Check for one of the warnings below; if there is none, open Glycosport on the phone.")}</dd></div>
        <div class="trouble-row"><dt>{t('<span class="chip warn-chip">actualitzat fa 12 min</span> en groc', '<span class="chip warn-chip">actualizado hace 12 min</span> en amarillo', '<span class="chip warn-chip">updated 12 min ago</span> in yellow')}</dt><dd>{t("La lectura té més de 10 minuts. Pot passar un moment; si dura, és un dels casos d'aquí sota.", 'La lectura tiene más de 10 minutos. Puede pasar un momento; si dura, es uno de los casos de aquí abajo.', 'The reading is more than 10 minutes old. It can happen briefly; if it lasts, it is one of the cases below.')}</dd></div>
        <div class="trouble-row os-ios"><dt>{t('<span class="chip warn-chip">Sense dades servidor</span> (iPhone)', '<span class="chip warn-chip">Sin datos servidor</span> (iPhone)', '<span class="chip warn-chip">No server data</span> (iPhone)')}</dt><dd>{t("El núvol fa estona que no rep cap lectura. Amb CareLink, revisa MiniMed Mobile, la cobertura del telèfon i el Bluetooth de la bomba; amb LibreLinkUp o Dexcom, l'app del sensor. Actualitzar Glycosport no ho arregla: el núvol no té cap lectura nova.", 'La nube hace rato que no recibe ninguna lectura. Con CareLink, revisa MiniMed Mobile, la cobertura del teléfono y el Bluetooth de la bomba; con LibreLinkUp o Dexcom, la app del sensor. Actualizar Glycosport no lo arregla: la nube no tiene ninguna lectura nueva.', "The cloud hasn't had a reading for a while. With CareLink, check MiniMed Mobile, the phone's signal and the pump's Bluetooth; with LibreLinkUp or Dexcom, the sensor app. Refreshing Glycosport won't help: the cloud has no new reading.")}</dd></div>
        <div class="trouble-row"><dt>{t('<span class="chip warn-chip">Obre Glycosport i comprova cobertura</span>', '<span class="chip warn-chip">Abre Glycosport y revisa cobertura</span>', '<span class="chip warn-chip">Open Glycosport and check signal</span>')}</dt><dd>{t("El telèfon fa més de 10 minuts que no respon. A l'iPhone, normalment és que Glycosport s'ha tancat: obre'l. Comprova també que el telèfon té Internet i que Garmin Connect està connectat al rellotge.", 'El teléfono lleva más de 10 minutos sin responder. En el iPhone, normalmente es que Glycosport se ha cerrado: ábrelo. Comprueba también que el teléfono tiene Internet y que Garmin Connect está conectado al reloj.', "The phone hasn't answered for over 10 minutes. On iPhone this usually means Glycosport was closed: open it. Also check that the phone has internet and that Garmin Connect is connected to the watch.")}</dd></div>
        <div class="trouble-row os-android"><dt>{t('A Android no arriba cap lectura (MiniMed Mobile)', 'En Android no llega ninguna lectura (MiniMed Mobile)', 'No readings on Android (MiniMed Mobile)')}</dt><dd>{t("A Ajustos → Font de dades, comprova que Glycosport té l'accés a les notificacions i que MiniMed Mobile en mostra. En alguns mòbils cal treure Glycosport de l'optimització de bateria.", 'En Ajustes → Fuente de datos, comprueba que Glycosport tiene acceso a las notificaciones y que MiniMed Mobile las muestra. En algunos móviles hay que excluir Glycosport de la optimización de batería.', 'In Settings → Data source, check that Glycosport has notification access and that MiniMed Mobile shows its notification. Some phones need Glycosport excluded from battery optimisation.')}</dd></div>
        <div class="trouble-row"><dt>{t('Usuari o contrasenya incorrectes (LibreLinkUp o Dexcom)', 'Usuario o contraseña incorrectos (LibreLinkUp o Dexcom)', 'Wrong username or password (LibreLinkUp or Dexcom)')}</dt><dd>{t("Amb LibreLinkUp, fes servir el compte de seguidor de l'app LibreLinkUp, no el de LibreLink. Amb Dexcom, el compte de la persona amb el sensor, no el d'un seguidor, i la regió del compte correcta.", 'Con LibreLinkUp, usa la cuenta de seguidor de la app LibreLinkUp, no la de LibreLink. Con Dexcom, la cuenta de la persona con el sensor, no la de un seguidor, y la región de la cuenta correcta.', "With LibreLinkUp, use the follower account of the LibreLinkUp app, not the LibreLink one. With Dexcom, the account of the person with the sensor, not a follower's, and the right account region.")}</dd></div>
        <div class="trouble-row"><dt>{t('El compte funciona, però encara no hi ha cap lectura del sensor', 'La cuenta funciona, pero todavía no hay ninguna lectura del sensor', 'The account works, but there is no sensor reading yet')}</dt><dd>{t("El núvol encara no té cap lectura. Comprova que l'app del sensor està connectada i comparteix les dades. Amb Dexcom, cal almenys un seguidor configurat a Compartir.", 'La nube todavía no tiene ninguna lectura. Comprueba que la app del sensor está conectada y comparte los datos. Con Dexcom, hace falta al menos un seguidor configurado en Compartir.', "The cloud has no reading yet. Check that the sensor app is connected and sharing. With Dexcom, at least one follower must be set up in Share.")}</dd></div>
        <div class="trouble-row os-ios"><dt>{t('La sessió de CareLink ha caducat (iPhone)', 'La sesión de CareLink ha caducado (iPhone)', 'The CareLink session has expired (iPhone)')}</dt><dd>{t('Torna-la a connectar a Ajustos → Connectar CareLink.', 'Vuelve a conectarla en Ajustes → Conectar CareLink.', 'Connect it again in Settings → Connect CareLink.')}</dd></div>
        <div class="trouble-row"><dt>{t("El Data Field no surt a l'activitat", 'El Data Field no sale en la actividad', "The Data Field isn't in the activity")}</dt><dd>{t("Afegeix-lo a una pantalla de dades a la configuració de l'activitat del rellotge. Si no és a la llista de camps, torna'l a instal·lar des de Connect IQ.", 'Añádelo a una pantalla de datos en la configuración de la actividad del reloj. Si no está en la lista de campos, vuelve a instalarlo desde Connect IQ.', "Add it to a data screen in the activity's settings on the watch. If it isn't in the list of fields, reinstall it from Connect IQ.")}</dd></div>
        <div class="trouble-row"><dt>{t('Les anotacions de CH o insulina no surten a la sessió', 'Las anotaciones de HC o insulina no salen en la sesión', 'Carb or insulin entries are missing from the session')}</dt><dd>{t('El rellotge les guarda i les envia quan el telèfon torna a ser a prop. Obre Glycosport amb el rellotge connectat i espera uns minuts.', 'El reloj las guarda y las envía cuando el teléfono vuelve a estar cerca. Abre Glycosport con el reloj conectado y espera unos minutos.', 'The watch keeps them and sends them when the phone is back in range. Open Glycosport with the watch connected and wait a few minutes.')}</dd></div>
        <div class="trouble-row os-ios"><dt>{t('Glycosport i MiniMed Mobile no coincideixen (iPhone)', 'Glycosport y MiniMed Mobile no coinciden (iPhone)', "Glycosport and MiniMed Mobile don't match (iPhone)")}</dt><dd>{t('És el retard normal de CareLink, uns 6 minuts: MiniMed Mobile va un valor per davant.', 'Es el retraso normal de CareLink, unos 6 minutos: MiniMed Mobile va un valor por delante.', "That's CareLink's normal delay, about 6 minutes: MiniMed Mobile is one value ahead.")}</dd></div>
      </dl>
      <p class="trouble-foot">{t("Si no ho resols, a l'iPhone ves a Ajustos → Sincronització → Registre, comparteix-lo i escriu a <a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>. El registre no conté valors de glucosa.",
                                 "Si no lo resuelves, en el iPhone ve a Ajustes → Sincronización → Registro, compártelo y escribe a <a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>. El registro no contiene valores de glucosa.",
                                 "If that doesn't fix it, on iPhone go to Settings → Sync → Log, share it and write to <a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>. The log contains no glucose values.")}</p>
      <div class="scale">
        <h3>{t("Escala de frescor del rellotge", "Escala de frescura del reloj", "The watch's freshness scale")}</h3>
        <div class="scale-bar" aria-hidden="true"><span></span><span></span><span></span></div>
        <div class="scale-marks">
          <span>{t("0 a 10 min", "0 a 10 min", "0 to 10 min")}{t("recent: el valor es mostra", "reciente: se muestra el valor", "recent: the value shows", "small")}</span>
          <span>{t("10 a 15", "10 a 15", "10 to 15")}{t("antiga: l'edat es posa groga", "antigua: la edad se pone amarilla", "old: the age turns yellow", "small")}</span>
          <span>&gt;15{t("«--»: mai com a actual", "«--»: nunca como actual", "«--»: never shown as current", "small")}</span>
        </div>
      </div>
      {DISCLAIMER}
      </div>
    </section>
  </main>

  {FOOTER}
  <noscript><style>.watch-stage, .session {{ display: none !important; }}</style></noscript>
"""

RIDE_JS = f"""<script>
(() => {{
  const codes = ["ca", "es", "en"];
  const stored = (() => {{ try {{ return localStorage.getItem("glycosport-lang"); }} catch (e) {{ return null; }} }})();
  const fromHash = codes.find(c => location.hash === "#" + c);
  const fromBrowser = (navigator.language || "").slice(0, 2);
  const fixed = document.documentElement.dataset.fixedLang;   // set on the one-language pages
  let lang = fixed || fromHash || stored || (codes.includes(fromBrowser) ? fromBrowser : "ca");

  // Example outing, 6 hours: glucose every 30 min (mg/dL), elevation (m) up to the summit at
  // minute 210 and back down; the carb entries come from the plot (data-at).
  const DUR = {RIDE_MIN}, STEP = 30, PEAK = 210;
  const G = [196, 178, 150, 128, 140, 152, 138, 120, 104, 84, 68, 86, 112];
  const E = [120, 150, 185, 215, 240, 262, 285, 300, 290, 255, 210, 165, 130];
  const CARBS = [...document.querySelectorAll(".mark-label")].map(e => Number(e.dataset.at));
  const $ = id => document.getElementById(id);
  const ride = !!$("plot");   // only the landing page has the example outing
  const spline = (arr, m) => {{
    const i = Math.min(Math.floor(m / STEP), arr.length - 2), u = m / STEP - i;
    const p0 = arr[Math.max(i - 1, 0)], p1 = arr[i], p2 = arr[i + 1], p3 = arr[Math.min(i + 2, arr.length - 1)];
    return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u);
  }};
  const X = m => 24 + m / DUR * 952;                  // 24-unit inset so the end dot is not clipped
  const Y = g => 18 + (230 - g) / 190 * 196;          // 40–230 mg/dL
  const YE = e => 240 - (e - 60) / 260 * 110;          // terrain in the lower band
  const pct = (v, total) => (v / total * 100) + "%";
  const level = g => (g < 70 || g > 250) ? "critical" : g > 180 ? "high" : "range";
  const css = name => getComputedStyle(document.documentElement).getPropertyValue(name).trim();
  const paper = {{ range: css("--ink"), high: css("--high-ink"), critical: css("--low-ink") }};
  const face = {{ range: "var(--range-in)", high: "var(--range-high)", critical: "var(--range-critical)" }};

  function drawPlot() {{
    let d = "", t = "M0 240";
    for (let m = 0; m <= DUR; m += 2) {{
      const g = spline(G, m), x = X(m);
      d += (m ? " L" : "M") + x.toFixed(1) + " " + Y(g).toFixed(1);
      t += " L" + x.toFixed(1) + " " + YE(spline(E, m)).toFixed(1);
    }}
    $("p-glucose").setAttribute("d", d);
    $("p-terrain").setAttribute("d", t + " L1000 240 Z");
    $("p-band").setAttribute("y", Y(180)); $("p-band").setAttribute("height", Y(70) - Y(180));
    document.querySelectorAll(".p-carbs").forEach(l => {{ l.setAttribute("x1", X(l.dataset.at)); l.setAttribute("x2", X(l.dataset.at)); }});
    $("thr-high").style.top = pct(Y(180), 240); $("thr-low").style.top = pct(Y(70), 240);
    document.querySelectorAll(".mark-label").forEach(e => {{ e.style.left = pct(X(Number(e.dataset.at)), 1000); }});
    $("p-gap").setAttribute("x", X(GAP[0])); $("p-gap").setAttribute("width", X(GAP[1]) - X(GAP[0]));
    $("gap-label").style.left = pct(X((GAP[0] + GAP[1]) / 2), 1000);
  }}

  const ARROWS = [[2, -45], [1, 0], [-1, 45], [-2, 90]];   // slope per minute → rotation of the ↗ glyph
  function arrowFor(m) {{
    const lo = Math.max(m - 6, 0), hi = Math.min(m + 6, DUR);
    const slope = (spline(G, hi) - spline(G, lo)) / (hi - lo);
    for (const [min, rot] of ARROWS) if (slope >= min) return rot;
    return 135;
  }}
  // Reading age as on iPhone: CareLink delivers each reading about 6 min old. From minute 235
  // no new reading arrives (no signal on the descent): the watch keeps the last value and its
  // age grows, turning yellow after 10 min and "--" after 15 min, exactly like the Glance.
  const GAP = [235, 280];
  const AGE = {{ ca: n => "actualitzat fa " + n + " min", es: n => "actualizado hace " + n + " min", en: n => "updated " + n + " min ago" }};
  const SAVED = {{ ca: "CH DESATS", es: "CH GUARDADOS", en: "CH SAVED" }};
  const inGap = m => m >= GAP[0] && m < GAP[1];
  // Words for assistive technology: the arrow and colours are visual only.
  const TREND = {{ ca: {{"-45": "pujant ràpid", "0": "pujant", "45": "estable", "90": "baixant", "135": "baixant ràpid"}},
                   es: {{"-45": "subiendo rápido", "0": "subiendo", "45": "estable", "90": "bajando", "135": "bajando rápido"}},
                   en: {{"-45": "rising fast", "0": "rising", "45": "steady", "90": "falling", "135": "falling fast"}} }};
  const SAY = {{
    ca: {{ none: n => "sense lectura recent, l'última és de fa " + n + " min", label: "Minut de la sortida d'exemple",
          watch: "Rellotge d'exemple", group: "Idioma", saved: "CH desats" }},
    es: {{ none: n => "sin lectura reciente, la última es de hace " + n + " min", label: "Minuto de la salida de ejemplo",
          watch: "Reloj de ejemplo", group: "Idioma", saved: "HC guardados" }},
    en: {{ none: n => "no recent reading, the last one is " + n + " min old", label: "Minute of the example ride",
          watch: "Example watch", group: "Language", saved: "carbs saved" }} }};
  const ageAt = m => inGap(m) ? 6 + Math.floor(m - GAP[0]) : 6;   // about 6 min, as CareLink on iPhone
  const clock = m => m < 60 ? m + " min" : Math.floor(m / 60) + " h " + String(m % 60).padStart(2, "0") + " min";
  let minute = 0;

  function paint() {{
    if (!ride) return;
    const age = ageAt(minute);
    const shown = Math.max(0, minute - age);                // the reading on the watch was measured `age` min ago
    const g = Math.round(spline(G, shown)), l = level(g);
    const stale = age > 15;
    const watch = $("watch");
    watch.style.setProperty("--v", stale ? face.range : face[l]);
    watch.style.setProperty("--a", age > 10 ? "#E8C547" : "#FFFFFF");
    $("w-value").textContent = stale ? "--" : g;
    $("w-arrow").style.visibility = stale ? "hidden" : "visible";
    $("w-arrow").style.transform = "rotate(" + arrowFor(shown) + "deg)";
    const saved = CARBS.some(c => minute >= c && minute < c + 10);
    $("w-age").innerHTML = AGE[lang](age) + (saved ? '<span class="saved">' + SAVED[lang] + '</span>' : "");
    $("s-clock").textContent = clock(Math.round(minute));
    const left = pct(X(minute), 1000);
    $("s-cursor").style.left = left;
    $("s-dot").style.left = left;
    $("s-dot").style.top = pct(Y(spline(G, minute)), 240);
    $("s-dot").style.setProperty("--dotc", paper[level(spline(G, minute))]);   // the real glucose now
    const way = $("m-way"), pin = $("m-pin");                   // the same minute on the map's trail
    if (way && pin) {{
      const up = minute <= PEAK ? minute / PEAK : 1 - (minute - PEAK) / (DUR - PEAK);   // up to the summit and back
      const at = way.getPointAtLength(way.getTotalLength() * Math.min(Math.max(up, 0), 1));
      pin.setAttribute("cx", at.x.toFixed(1)); pin.setAttribute("cy", at.y.toFixed(1));
      pin.style.setProperty("--pinc", level(spline(G, minute)) === "range" ? "var(--clay)" : face[level(spline(G, minute))]);
    }}
    const read = $("s-read");                                   // when the watch's reading was measured
    read.hidden = stale;
    read.style.left = pct(X(shown), 1000);
    read.style.top = pct(Y(spline(G, shown)), 240);
    $("scrub").value = Math.round(minute);
    const glyph = '<svg class="tr" viewBox="0 0 24 24" aria-hidden="true" style="transform:rotate(' + arrowFor(shown) + 'deg)"><path d="M6 18 L18 6 M9 6 H18 V15" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    $("s-mini").innerHTML = '<b style="color:' + (stale ? "var(--ink)" : paper[l]) + '">' + (stale ? "--" : g + " " + glyph) + '</b> '
      + '<span style="color:' + (age > 10 ? "#7D5700" : "var(--muted)") + '">' + AGE[lang](age) + '</span>';
    // Spoken form of the same state, without a live region so autoplay never floods a screen reader.
    const say = SAY[lang];
    const reading = stale ? say.none(age) : g + " mg/dL, " + TREND[lang][String(arrowFor(shown))] + ", " + AGE[lang](age);
    const spoken = clock(Math.round(minute)) + ": " + reading + (saved ? ", " + say.saved : "");
    $("scrub").setAttribute("aria-valuetext", spoken);
    $("scrub").setAttribute("aria-label", say.label);
    watch.setAttribute("aria-label", say.watch + ", " + spoken);
  }}

  // One authored moment: the ride plays once through, then waits for the reader.
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  let playing = ride && !still, started = null;
  // Six hours in about 21 s, as fast as the old 60-minute example; the grey stretch plays 3 times
  // slower so the stale reading is seen.
  const SLOW = 3, UNITS = DUR + (GAP[1] - GAP[0]) * (SLOW - 1);
  const RIDE_MS = Math.round(21000 * UNITS / DUR);
  function minuteAt(p) {{
    let t = p * UNITS;
    if (t <= GAP[0]) return t;
    t -= GAP[0];
    const slow = (GAP[1] - GAP[0]) * SLOW;
    if (t <= slow) return GAP[0] + t / SLOW;
    return GAP[1] + (t - slow);
  }}
  function frame(now) {{
    if (!playing) return;
    if (started === null) started = now;
    const p = Math.min((now - started) / RIDE_MS, 1);
    minute = minuteAt(p);
    paint();
    if (p < 1) requestAnimationFrame(frame); else stop();
  }}
  const stop = () => {{ playing = false; if (ride) $("replay").dataset.playing = "false"; }};
  if (ride) {{
  $("replay").addEventListener("click", () => {{
    if (playing) return stop();
    $("replay").dataset.playing = "true"; started = null; playing = true; requestAnimationFrame(frame);
  }});
  const scrub = $("scrub");
  scrub.addEventListener("input", () => {{ stop(); minute = Number(scrub.value); paint(); }});
  ["pointerdown", "focus", "keydown"].forEach(e => scrub.addEventListener(e, stop));
  if (still) {{ minute = CARBS[0]; $("replay").dataset.playing = "false"; }}
  drawPlot();
  }}

  function setLang(next) {{
    lang = next;
    document.body.dataset.lang = lang;
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-set]").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.set === lang)));
    document.querySelector(".langs").setAttribute("aria-label", SAY[lang].group);
    try {{ localStorage.setItem("glycosport-lang", lang); }} catch (e) {{}}
    if (!fixed && (!location.hash || codes.some(c => location.hash === "#" + c))) {{
      try {{ history.replaceState(null, "", "#" + lang); }} catch (e) {{}}
    }}
    paint();
  }}
  document.querySelectorAll("[data-set]").forEach(b => b.addEventListener("click", () => setLang(b.dataset.set)));
  if (!fixed) addEventListener("hashchange", () => {{ const code = codes.find(c => location.hash === "#" + c); if (code) setLang(code); }});
  // Copy the address: mail links may not open everywhere, so the address is always copyable.
  const COPIED = {{ ca: "Copiat", es: "Copiado", en: "Copied" }};
  const KEYS = {{ ca: "Ctrl+C o ⌘C", es: "Ctrl+C o ⌘C", en: "Ctrl+C or ⌘C" }};
  const status = $("copy-status");
  document.querySelectorAll("[data-copy]").forEach(button => button.addEventListener("click", () => {{
    const label = button.innerHTML;
    const show = text => {{
      button.textContent = text;
      status.textContent = text;
      setTimeout(() => {{ button.innerHTML = label; status.textContent = ""; }}, 2400);
    }};
    const done = () => show(COPIED[lang]);
    const select = () => {{
      const link = button.previousElementSibling.querySelector('a[href^="mailto:"]') || button.previousElementSibling;
      const range = document.createRange();
      range.selectNodeContents(link);
      const sel = getSelection(); sel.removeAllRanges(); sel.addRange(range);
      show(KEYS[lang]);
    }};
    try {{ navigator.clipboard.writeText(button.dataset.copy).then(done, select); }} catch (e) {{ select(); }}
  }}));
  setLang(lang);
  // Play when the ride is on screen (below the watch on phones), once.
  if (playing) {{
    const seen = new IntersectionObserver(entries => {{
      if (entries.some(e => e.isIntersecting)) {{ seen.disconnect(); setTimeout(() => requestAnimationFrame(frame), 400); }}
    }}, {{ threshold: 0.35 }});
    seen.observe($("plot"));
  }}
}})();
</script>
"""

PAGE_JS = """<script>
(() => {
  const pick = document.getElementById("os-pick");
  if (pick) {
    let os = null;
    try { os = localStorage.getItem("glycosport-os"); } catch (e) {}
    if (os === null) os = /iPhone|iPad|iPod/.test(navigator.userAgent) ? "ios" : /Android/.test(navigator.userAgent) ? "android" : "";
    const set = v => {
      if (v) document.body.dataset.os = v; else delete document.body.dataset.os;
      pick.querySelectorAll("button").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.os === v)));
    };
    set(os);
    pick.hidden = false;
    pick.addEventListener("click", e => {
      const b = e.target.closest("button");
      if (!b) return;
      set(b.dataset.os);
      try { localStorage.setItem("glycosport-os", b.dataset.os); } catch (e) {}
      document.dispatchEvent(new CustomEvent("glycosport:os", { detail: b.dataset.os }));
    });
  }
  // The jump links stay pinned to the top once scrolled past, and go back to their place above it.
  const slot = document.querySelector(".jump-slot"), jump = slot && slot.querySelector(".jump");
  if (jump) {
    // A passive scroll check, at most once a frame. Not an IntersectionObserver: inside the cross-origin
    // frame the page is published in, observers ignore rootMargin and the bar stayed pinned at the top.
    let ticking = false;
    const place = () => {
      ticking = false;
      if (!jump.classList.contains("stuck")) slot.style.height = jump.offsetHeight + "px";
      jump.classList.toggle("stuck", slot.getBoundingClientRect().top < 0);
    };
    addEventListener("scroll", () => { if (!ticking) { ticking = true; requestAnimationFrame(place); } }, { passive: true });
    addEventListener("resize", () => { jump.classList.remove("stuck"); place(); });
    place();
  }
  // Mark the link of the section being read: the last target whose top has passed 35 % of the window.
  if (jump) {
    const links = [...jump.querySelectorAll('a[href^="#"]')];
    const targets = links.map(a => document.getElementById(a.hash.slice(1)));
    let busy = false;
    const mark = () => {
      busy = false;
      const line = innerHeight * .35;
      let current = -1;
      targets.forEach((el, i) => { if (el && el.getBoundingClientRect().top <= line && el.getBoundingClientRect().bottom > 0) current = i; });
      if (targets.every(el => el && el.getBoundingClientRect().bottom < line)) current = -1;
      links.forEach((a, i) => i === current ? a.setAttribute("aria-current", "location") : a.removeAttribute("aria-current"));
    };
    addEventListener("scroll", () => { if (!busy) { busy = true; requestAnimationFrame(mark); } }, { passive: true });
    mark();
  }
  // The app section: iPhone or Android; in each, the tabs, the open workout and back, as in the app.
  const appSec = document.getElementById("app");
  if (appSec) {
    const tabOf = { now: "now", sessions: "sessions", session: "sessions", settings: "settings" };
    const go = (dev, view) => {
      dev.querySelectorAll(".view").forEach(v => { v.hidden = v.dataset.view !== view; });
      dev.querySelectorAll(".navimg").forEach(n => { n.hidden = n.dataset.for !== tabOf[view]; });
      dev.querySelectorAll('[role="tab"]').forEach(b => {
        const on = b.dataset.go === tabOf[view];
        b.setAttribute("aria-selected", String(on));
        b.tabIndex = on ? 0 : -1;   // one tab stop for the bar; the arrows move between tabs
      });
      const sc = dev.querySelector(".scroller");
      sc.scrollTop = 0;
      sc.classList.toggle("at-end", sc.scrollHeight <= sc.clientHeight + 2);
      const hint = dev.querySelector(".hot.open");
      hint.classList.remove("hint");
      if (view === "sessions") { void hint.offsetWidth; hint.classList.add("hint"); }
    };
    appSec.querySelectorAll(".scroller").forEach(sc => sc.addEventListener("scroll", () =>
      sc.classList.toggle("at-end", sc.scrollTop + sc.clientHeight >= sc.scrollHeight - 6), { passive: true }));
    const show = platform => {
      appSec.dataset.platform = platform;
      appSec.querySelectorAll(".app-pick button").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.platform === platform)));
    };
    show(document.body.dataset.os === "android" ? "android" : "ios");
    // One platform choice for the whole page: the guide's picker and this one move together.
    document.addEventListener("glycosport:os", e => { if (e.detail) show(e.detail); });
    // Warm the screens of the language in use once the phone comes near, so a tab never opens on black.
    if ("IntersectionObserver" in window) {
      const warm = new IntersectionObserver(([e]) => {
        if (!e.isIntersecting) return;
        warm.disconnect();
        const lang = document.body.dataset.lang || "ca";
        appSec.querySelectorAll(".screen img.l-" + lang).forEach(img => { const im = new Image(); im.src = img.currentSrc || img.src; });
      }, { rootMargin: "600px 0px" });
      warm.observe(appSec);
    }
    appSec.addEventListener("click", e => {
      const p = e.target.closest(".app-pick button");
      if (p) {
        show(p.dataset.platform);
        document.querySelector('#os-pick [data-os="' + p.dataset.platform + '"]')?.click();
        return;
      }
      const b = e.target.closest("[data-go]");
      if (b) go(b.closest(".device"), b.dataset.go);
    });
    appSec.addEventListener("keydown", e => {
      const b = e.target.closest('[role="tab"]');
      const step = { ArrowRight: 1, ArrowLeft: -1, Home: -9, End: 9 }[e.key];
      if (!b || !step) return;
      e.preventDefault();
      const tabs = [...b.parentElement.querySelectorAll('[role="tab"]')];
      const next = tabs[Math.max(0, Math.min(tabs.length - 1, tabs.indexOf(b) + step))];
      go(next.closest(".device"), next.dataset.go);
      next.focus();
    });
  }
  // Policies open in a dialog over the page (Escape, the close button or the backdrop closes it).
  const dialogs = { "privacy-policy.html": "dlg-privacy", "cookies.html": "dlg-cookies" };
  document.addEventListener("click", e => {
    const a = e.target.closest("a[href]");
    const id = a && dialogs[a.getAttribute("href")];
    const dlg = id && document.getElementById(id);
    if (!dlg || typeof dlg.showModal !== "function") return;
    e.preventDefault();
    document.querySelectorAll("dialog.policy[open]").forEach(d => d.close());
    dlg.showModal();
    dlg.querySelector(".policy-body").scrollTop = 0;
  });
  document.querySelectorAll("dialog.policy").forEach(d => d.addEventListener("click", e => {
    if (e.target === d || e.target.closest("[data-close]")) d.close();
  }));
  // The compact readout above the chart is only for when the watch itself is off screen.
  const watch = document.getElementById("watch");
  if (watch && "IntersectionObserver" in window) {
    new IntersectionObserver(([e]) => document.body.classList.toggle("watch-on", e.isIntersecting)).observe(watch);
  }
})();
</script>
"""

# --- The map field: contour lines and shaded relief from one synthetic terrain (store/tools/topo.py) ---
import importlib.util
_spec = importlib.util.spec_from_file_location("topo", ROOT / "store/tools/topo.py")
topo = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(topo)

ROUTE = f"""<svg class="route" viewBox="0 0 1600 900" preserveAspectRatio="xMidYMax slice" aria-hidden="true">
  <g class="graticule">
    <path d="M472.9 0V900M776.3 0V900M1079.7 0V900M0 601.7H1600M0 258H1600"/>
    <text x="482" y="84">86°48′ E</text><text x="786" y="84">86°50′ E</text><text x="1090" y="84">86°52′ E</text>
    <text x="880" y="592">28°00′ N</text><text x="880" y="248">28°02′ N</text>
  </g>
  <g class="north" transform="translate(1110 170)"><path d="M0 34V-26M-9 -12 0 -30 9 -12"/><text x="0" y="62">N</text></g>
  <g class="scale" transform="translate(470 150)">
    <rect width="92.5" height="9"/><rect class="w" x="92.5" width="92.5" height="9"/>
    <text x="0" y="-10">0</text><text x="92.5" y="-10">1</text><text x="185" y="-10">2 km</text>
  </g>
  <path class="trail halo" pathLength="1000" style="--len:1000" d="M650 900 C680 868 712 836 736 802 L752 776 L724 752 L754 726 L726 702 L750 680 L731 647 L724 612 L726 575 L738 540 L722 505 L734 470 L722 440"/>
  <path class="trail" pathLength="1000" style="--len:1000" d="M650 900 C680 868 712 836 736 802 L752 776 L724 752 L754 726 L726 702 L750 680 L731 647 L724 612 L726 575 L738 540 L722 505 L734 470 L722 440"/>
  <circle class="stop" cx="736" cy="802" r="11"/><circle class="stop" cx="731" cy="647" r="9"/>
  <path id="m-way" d="M736 802 L752 776 L724 752 L754 726 L726 702 L750 680 L731 647 L724 612 L726 575 L738 540 L722 505 L734 470 L722 440" fill="none" stroke="none"/>
  <circle class="pin" id="m-pin" cx="736" cy="802" r="15"/>
  <path class="peak" d="M708 440 l14 -24 l14 24 z"/>
</svg>"""
TOPO = topo.svg().replace('xMidYMid slice', 'xMidYMax slice').replace('aria-hidden="true">', 'aria-hidden="true"><image href="img/relleu.webp" width="1600" height="900" preserveAspectRatio="none"/>', 1)

def typographic(html):
    """Curly apostrophes, no break between a number and its unit, a real ellipsis,
    only in visible text (never inside tags, scripts or styles)."""
    parts = re.split(r'(<script\b.*?</script>|<style\b.*?</style>|<[^>]+>)', html, flags=re.S)
    units = r'(min|g|U|s|h|mg/dL|mmol/L|mm|km|m)\b'
    for i, part in enumerate(parts):
        if not part or part.startswith('<'):
            continue
        part = re.sub(r"(?<=\w)'(?=\w)", "\u2019", part)
        part = re.sub(r'(\d) ' + units, '\\1\u00a0\\2', part)
        part = part.replace('...', '\u2026')
        parts[i] = part
    return ''.join(parts)


LANDING = LANDING.replace("{TOPO}", TOPO).replace("{ROUTE}", ROUTE)


def source(body):
    """One trilingual page: head, body, scripts, with typographic punctuation in the visible text."""
    return typographic(HEAD + '<div class="page">\n  ' + body + "\n</div>\n" + RIDE_JS + PAGE_JS)


(WEB / "css" / "site.css").write_text(CSS)   # the page styles, shared by the three languages
SOURCES = {"": source(LANDING)}   # file suffix -> trilingual page


# --- One page per language, for search engines (web/ca.html, es.html, en.html) ---------------
# The page above is built trilingual; a search engine needs one language per address, so each
# page keeps only its language's text and carries a full head.
# Set SITE_URL to the address the web folder is served from (e.g. "https://glycosport.cat")
# to add canonical, hreflang, og:url and the sitemap; without it they are left out (a warning).
SITE_URL = "https://glycosport.yogaiabcn.org"
LANGS = ("ca", "es", "en")
LANG_NAMES = {"ca": "Català", "es": "Español", "en": "English"}
SEO = {
    "ca": ("Glycosport | Glucosa al rellotge esportiu – Guia d'ús",
           "Aprèn a utilitzar Glycosport per veure la glucosa al rellotge mentre entrenes i analitzar-la juntament amb les teves dades esportives."),
    "es": ("Glycosport | Glucosa en el reloj deportivo – Guía de uso",
           "Aprende a usar Glycosport para ver la glucosa en el reloj mientras entrenas y analizarla junto con tus datos deportivos."),
    "en": ("Glycosport | Glucose on your sports watch – User guide",
           "Learn how to use Glycosport to see your glucose on your watch while you train and analyse it alongside your sports data."),
}
LOCALES = {"ca": "ca_ES", "es": "es_ES", "en": "en_GB"}
VOID = {"img", "br", "hr", "input", "meta", "link", "source"}


def keep_language(html, lang):
    """Removes every element marked for another language (class "l l-xx", built by t() and the
    screen helpers), nested ones included, without touching scripts and styles."""
    skip = [m.span() for m in re.finditer(r'<(script|style)\b.*?</\1>', html, re.S)]
    opener = re.compile(r'<(\w+)\b[^>]*\bclass="l l-(ca|es|en)\b[^"]*"[^>]*>')
    out, pos = [], 0
    for m in opener.finditer(html):
        if m.start() < pos or any(a <= m.start() < b for a, b in skip) or m.group(2) == lang:
            continue
        tag, end = m.group(1), m.end()
        if tag not in VOID:
            depth = 1
            for t2 in re.compile(r'<(/?)%s\b[^>]*>' % tag).finditer(html, m.end()):
                depth += -1 if t2.group(1) else 1
                if depth == 0:
                    end = t2.end()
                    break
        out.append(html[pos:m.start()])
        pos = end
    out.append(html[pos:])
    return "".join(out)


def language_page(lang, suffix):
    page = keep_language(SOURCES[suffix], lang).replace("@L@", lang).replace("@J@", {"ca": "Seccions", "es": "Secciones", "en": "Sections"}[lang])
    # The language switch links the three pages instead of hiding text.
    switch = "".join(
        f'<a href="{code}{suffix}.html" lang="{code}" hreflang="{code}" aria-label="{LANG_NAMES[code]}"'
        + (' aria-current="page"' if code == lang else "") + f'>{code.upper()}</a>'
        for code in LANGS)
    page = re.sub(r'(<div class="langs" role="group" aria-label="Idioma">).*?(</div>)',
                  lambda m: m.group(1) + switch + m.group(2), page, count=1, flags=re.S)
    title, description = SEO[lang]
    head = [f'<meta name="description" content="{description}">',
            '<link rel="icon" href="img/icon-32.png" sizes="32x32">',
            '<link rel="apple-touch-icon" href="img/icon-180.png">',
            '<meta property="og:type" content="website">',
            f'<meta property="og:title" content="{title}">',
            f'<meta property="og:description" content="{description}">',
            f'<meta property="og:locale" content="{LOCALES[lang]}">',
            '<meta name="twitter:card" content="summary_large_image">']
    app = {"@context": "https://schema.org", "@type": "SoftwareApplication", "name": "Glycosport",
           "applicationCategory": "HealthApplication", "operatingSystem": "iOS, Android, Garmin Connect IQ",
           "description": description, "inLanguage": lang, "isAccessibleForFree": True,
           "offers": {"@type": "Offer", "price": "0", "priceCurrency": "EUR"},
           "author": {"@type": "Person", "email": "glycosport@yogaiabcn.org"}}
    if SITE_URL:
        base = SITE_URL.rstrip("/")
        head.append(f'<link rel="canonical" href="{base}/{lang}{suffix}.html">')
        head += [f'<link rel="alternate" hreflang="{code}" href="{base}/{code}{suffix}.html">' for code in LANGS]
        head += [f'<link rel="alternate" hreflang="x-default" href="{base}/">',
                 f'<meta property="og:url" content="{base}/{lang}{suffix}.html">',
                 f'<meta property="og:image" content="{base}/img/og-{lang}.jpg">']
        app["url"] = f"{base}/{lang}{suffix}.html"
    else:
        head.append(f'<meta property="og:image" content="img/og-{lang}.jpg">')
    head.append('<script type="application/ld+json">' + json.dumps(app, ensure_ascii=False) + '</script>')
    page = page.replace('<title>Glycosport</title>', f'<title>{title}</title>\n' + "\n".join(head), 1)
    split = page.index('<link rel="stylesheet" href="css/site.css">') + len('<link rel="stylesheet" href="css/site.css">')
    return (f'<!doctype html>\n<html lang="{lang}" data-fixed-lang="{lang}">\n<head>\n{page[:split]}\n</head>\n'
            f'<body data-lang="{lang}">\n{page[split:]}\n</body>\n</html>\n')


for lang in LANGS:
    for suffix in SOURCES:
        built = language_page(lang, suffix)
        # Self-check: one language, one main heading and no unfilled link per page, or the build is broken.
        assert not re.search(r'class="l l-(?!%s\b)' % lang, built), f"{lang}{suffix}: text of another language left"
        assert len(re.findall(r'<h1\b', built)) == 1, f"{lang}{suffix}: not exactly one h1"
        assert "@L@" not in built and "@J@" not in built and "{TOPO}" not in built, f"{lang}{suffix}: placeholder left"
        (WEB / f"{lang}{suffix}.html").write_text(built)

# The root address picks the visitor's language, and lists the three for crawlers and no-JS.
root_links = "".join(f'<li><a href="{c}.html" hreflang="{c}" lang="{c}">{LANG_NAMES[c]}</a></li>' for c in LANGS)
root_alternates = "".join(f'<link rel="alternate" hreflang="{c}" href="{SITE_URL.rstrip("/")}/{c}.html">' for c in LANGS) if SITE_URL else ""
(WEB / "index.html").write_text(f"""<!doctype html>
<html lang="ca">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Glycosport</title>
<meta name="description" content="{SEO['ca'][1]}">
<link rel="icon" href="img/icon-32.png" sizes="32x32">
{root_alternates}
<script>
(() => {{ const codes = ["ca", "es", "en"]; let pick = null;
  try {{ pick = localStorage.getItem("glycosport-lang"); }} catch (e) {{}}
  const browser = (navigator.language || "").slice(0, 2);
  if (!codes.includes(pick)) pick = codes.includes(browser) ? browser : "ca";
  location.replace(pick + ".html"); }})();
</script>
</head>
<body><ul>{root_links}</ul></body>
</html>
""")
(WEB / "robots.txt").write_text("User-agent: *\nAllow: /\n" + (f"Sitemap: {SITE_URL.rstrip('/')}/sitemap.xml\n" if SITE_URL else ""))
if SITE_URL:
    base = SITE_URL.rstrip("/")
    urls = "".join(
        f"<url><loc>{base}/{c}{sx}.html</loc>" + "".join(f'<xhtml:link rel="alternate" hreflang="{o}" href="{base}/{o}{sx}.html"/>' for o in LANGS) + "</url>"
        for sx in SOURCES for c in LANGS) + f"<url><loc>{base}/privacy-policy.html</loc></url><url><loc>{base}/cookies.html</loc></url><url><loc>{base}/terms.html</loc></url>"
    (WEB / "sitemap.xml").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">' + urls + "</urlset>\n")
else:
    print("SEO: SITE_URL is not set: canonical, hreflang, og:url and sitemap.xml are left out.")
print("Pages:", ", ".join(f"web/{c}{sx}.html" for sx in SOURCES for c in LANGS), "and web/index.html")
