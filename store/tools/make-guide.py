#!/usr/bin/env python3
"""Builds docs/guia.html, the single public Glycosport page (video hero, then the guide), in Catalan, Spanish and English.
Also keeps docs/guia-esport.html, the earlier sport-style variant, for reference.

One layout, three texts. Every translatable piece is written once as (ca, es, en)
and rendered as three sibling elements; the page shows the chosen language.
Run from the repository root: python3 store/tools/make-guide.py
"""
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[2]
LOGO = re.search(r'url\("data:image/png;base64,[^"]+"\)', (ROOT / "docs/privacy-policy.html").read_text()).group(0)


def t(ca, es, en, tag="span", cls=""):
    extra = f" {cls}" if cls else ""
    return "".join(
        f'<{tag} class="l l-{code}{extra}" lang="{code}">{text}</{tag}>'
        for code, text in (("ca", ca), ("es", es), ("en", en))
    )


WATCHES = [
    ("Enduro", ["Enduro 3"]),
    ("fēnix", ["fēnix 7 / 7S / 7X", "fēnix 7 Pro / 7S Pro / 7X Pro", "fēnix 8 (43/47 mm)", "fēnix 8 Pro 47 mm",
               "fēnix 8 Solar (47/51 mm)", "fēnix E"]),
    ("epix", ["epix Pro (42/47/51 mm)"]),
    ("Forerunner", ["Forerunner 255 / 255S", "Forerunner 255 Music / 255S Music", "Forerunner 265 / 265S",
                    "Forerunner 955", "Forerunner 965", "Forerunner 970"]),
    ("Instinct", ["Instinct 3 AMOLED (45/50 mm)"]),
    ("Venu", ["Venu 3 / 3S"]),
]


def watch_list():
    rows = []
    for family, models in WATCHES:
        items = "".join(f"<li>{m}</li>" for m in models)
        rows.append(f'<div class="family"><h4>{family}</h4><ul>{items}</ul></div>')
    return "".join(rows)


# Store pages. The guide is published once the apps are public; until these are set,
# the download buttons render without a link and the build prints a warning.
STORES = {
    "apple": None,     # App Store page of the iPhone app
    "google": None,    # Google Play page of the Android app
    "garmin": None,    # Connect IQ store page (Glance and Data Field)
}
missing = [k for k, v in STORES.items() if not v]
if missing:
    print("NOT READY TO PUBLISH: store links missing (" + ", ".join(missing) + "); buttons show as coming soon.")


def store_button(key, label, hint, glyph):
    href = STORES[key]
    inner = f'{icon(glyph)}<span><small>{hint}</small>{label}</span>'
    if href:
        return f'<a class="store" href="{href}">{inner}</a>'
    soon = t(" (aviat)", " (pronto)", " (coming soon)", "span", "sr-only")
    return f'<span class="store soon">{inner}{soon}</span>'


# Icons: Phosphor, regular weight (MIT, @phosphor-icons/core 2.1.1), 256-unit viewBox, filled with currentColor.
PHONE = '<path d="M176,16H80A24,24,0,0,0,56,40V216a24,24,0,0,0,24,24h96a24,24,0,0,0,24-24V40A24,24,0,0,0,176,16ZM72,64H184V192H72Zm8-32h96a8,8,0,0,1,8,8v8H72V40A8,8,0,0,1,80,32Zm96,192H80a8,8,0,0,1-8-8v-8H184v8A8,8,0,0,1,176,224Z"/>'
WATCH = '<path d="M208,128a79.94,79.94,0,0,0-32.7-64.47l-6.24-34.38A16,16,0,0,0,153.32,16H102.68A16,16,0,0,0,86.94,29.15L80.7,63.53a79.9,79.9,0,0,0,0,128.94l6.24,34.38A16,16,0,0,0,102.68,240h50.64a16,16,0,0,0,15.74-13.15l6.24-34.38A79.94,79.94,0,0,0,208,128ZM102.68,32h50.64l3.91,21.55a79.75,79.75,0,0,0-58.46,0ZM64,128a64,64,0,1,1,64,64A64.07,64.07,0,0,1,64,128Zm89.32,96H102.68l-3.91-21.55a79.75,79.75,0,0,0,58.46,0ZM120,128V88a8,8,0,0,1,16,0v32h32a8,8,0,0,1,0,16H128A8,8,0,0,1,120,128Z"/>'
SHIELD = '<path d="M208,40H48A16,16,0,0,0,32,56v56c0,52.72,25.52,84.67,46.93,102.19,23.06,18.86,46,25.26,47,25.53a8,8,0,0,0,4.2,0c1-.27,23.91-6.67,47-25.53C198.48,196.67,224,164.72,224,112V56A16,16,0,0,0,208,40Zm0,72c0,37.07-13.66,67.16-40.6,89.42A129.3,129.3,0,0,1,128,223.62a128.25,128.25,0,0,1-38.92-21.81C61.82,179.51,48,149.3,48,112l0-56,160,0ZM82.34,141.66a8,8,0,0,1,11.32-11.32L112,148.69l50.34-50.35a8,8,0,0,1,11.32,11.32l-56,56a8,8,0,0,1-11.32,0Z"/>'
NO_CLOSE = '<path d="M213.92,210.62l-160-176A8,8,0,1,0,42.08,45.38L56,60.69V216a24,24,0,0,0,24,24h96a24,24,0,0,0,23.82-21.11l2.26,2.49a8,8,0,1,0,11.84-10.76ZM184,216a8,8,0,0,1-8,8H80a8,8,0,0,1-8-8V78.29l112,123.2ZM68.7,24a8,8,0,0,1,8-8H176a24,24,0,0,1,24,24V150.83a8,8,0,1,1-16,0V40a8,8,0,0,0-8-8H76.7A8,8,0,0,1,68.7,24Z"/>'
RUN = '<path d="M152,88a32,32,0,1,0-32-32A32,32,0,0,0,152,88Zm0-48a16,16,0,1,1-16,16A16,16,0,0,1,152,40Zm67.31,100.68c-.61.28-7.49,3.28-19.67,3.28-13.85,0-34.55-3.88-60.69-20a169.31,169.31,0,0,1-15.41,32.34,104.29,104.29,0,0,1,31.31,15.81C173.92,186.65,184,207.35,184,232a8,8,0,0,1-16,0c0-41.7-34.69-56.71-54.14-61.85-.55.7-1.12,1.41-1.69,2.1-19.64,23.8-44.25,36.18-71.63,36.18A92.29,92.29,0,0,1,31.2,208,8,8,0,0,1,32.8,192c25.92,2.58,48.47-7.49,67-30,12.49-15.14,21-33.61,25.25-47C86.13,92.35,61.27,111.63,61,111.84A8,8,0,1,1,51,99.36c1.5-1.2,37.22-29,89.51,6.57,45.47,30.91,71.93,20.31,72.18,20.19a8,8,0,1,1,6.63,14.56Z"/>'
CHART = '<path d="M232,208a8,8,0,0,1-8,8H32a8,8,0,0,1-8-8V48a8,8,0,0,1,16,0V156.69l50.34-50.35a8,8,0,0,1,11.32,0L128,132.69,180.69,80H160a8,8,0,0,1,0-16h40a8,8,0,0,1,8,8v40a8,8,0,0,1-16,0V91.31l-58.34,58.35a8,8,0,0,1-11.32,0L96,123.31l-56,56V200H224A8,8,0,0,1,232,208Z"/>'
BACK = '<path d="M168.49,199.51a12,12,0,0,1-17,17l-80-80a12,12,0,0,1,0-17l80-80a12,12,0,0,1,17,17L97,128Z"/>'   # Phosphor caret-left, bold
CLOSE = '<path d="M208.49,191.51a12,12,0,0,1-17,17L128,145,64.49,208.49a12,12,0,0,1-17-17L111,128,47.51,64.49a12,12,0,0,1,17-17L128,111l63.51-63.52a12,12,0,0,1,17,17L145,128Z"/>'   # Phosphor x, bold
LOCK = '<path d="M208,80H176V56a48,48,0,0,0-96,0V80H48A16,16,0,0,0,32,96V208a16,16,0,0,0,16,16H208a16,16,0,0,0,16-16V96A16,16,0,0,0,208,80ZM96,56a32,32,0,0,1,64,0V80H96ZM208,208H48V96H208V208Z"/>'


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


PHONES = {"android": "img/app", "ios": "img/iphone"}   # folders under docs/


def screen_imgs(platform, key):
    folder = PHONES[platform]
    out = []
    for lg, a in zip(("ca", "es", "en"), SCREENS[key]):
        w, h = webp_size(ROOT / "docs" / folder / f"{lg}-{key}.webp")
        out.append(f'<img class="l l-{lg}" lang="{lg}" src="{folder}/{lg}-{key}.webp" width="{w}" height="{h}" loading="lazy" decoding="async" alt="{a.replace(chr(34), "&quot;")}">')
    return "".join(out)


def nav_imgs(platform, key):
    folder = PHONES[platform]
    out = []
    for lg in ("ca", "es", "en"):
        w, h = webp_size(ROOT / "docs" / folder / f"{lg}-nav-{key}.webp")
        out.append(f'<img class="l l-{lg}" src="{folder}/{lg}-nav-{key}.webp" width="{w}" height="{h}" loading="lazy" decoding="async" alt="">')
    return "".join(out)


def phone(platform):
    folder = PHONES[platform]
    sw, sh = webp_size(ROOT / "docs" / folder / "status.webp")
    p = platform
    return f'''<figure class="device {p}" data-platform="{p}">
        <div class="screen">
          <img class="sbar" src="{folder}/status.webp" width="{sw}" height="{sh}" alt="">
          <div class="scroller" tabindex="0" role="region" aria-labelledby="app-title">
            <div class="view" data-view="now" role="tabpanel" id="{p}-now">{screen_imgs(p, "now")}</div>
            <div class="view" data-view="sessions" role="tabpanel" id="{p}-sessions" hidden>{screen_imgs(p, "sessions")}<button type="button" class="hot open" data-go="session"><span class="sr-only">{t("Obre la sortida", "Abre la salida", "Open the workout")}</span></button></div>
            <div class="view" data-view="session" hidden><button type="button" class="back" data-go="sessions">{icon(BACK)}<span class="sr-only">{t("Torna a Sessions", "Vuelve a Sesiones", "Back to Sessions")}</span></button>{screen_imgs(p, "session")}</div>
            <div class="view" data-view="settings" role="tabpanel" id="{p}-settings" hidden>{screen_imgs(p, "settings")}</div>
          </div>
          <div class="tabbar">
            <div class="navimg" data-for="now">{nav_imgs(p, "now")}</div>
            <div class="navimg" data-for="sessions" hidden>{nav_imgs(p, "sessions")}</div>
            <div class="navimg" data-for="settings" hidden>{nav_imgs(p, "settings")}</div>
            <div class="tabs" role="tablist">
              <button type="button" role="tab" data-go="now" aria-controls="{p}-now" aria-selected="true"><span class="sr-only">{t("Ara", "Ahora", "Now")}</span></button>
              <button type="button" role="tab" data-go="sessions" aria-controls="{p}-sessions" aria-selected="false"><span class="sr-only">{t("Sessions", "Sesiones", "Sessions")}</span></button>
              <button type="button" role="tab" data-go="settings" aria-controls="{p}-settings" aria-selected="false"><span class="sr-only">{t("Ajustos", "Ajustes", "Settings")}</span></button>
            </div>
          </div>
        </div>
      </figure>'''


def policy(file):
    """The three language sections of a policy page (docs/<file>), for a dialog on this page.
    The pages stay the source and keep working on their own."""
    html = (ROOT / "docs" / file).read_text()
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
HERO_H1 = f"""<h1>{t("La teva glucosa al canell mentre fas esport.",
               "Tu glucosa en la muñeca mientras haces deporte.",
               "Your glucose on your wrist while you train.")}</h1>"""
HERO_INTRO = f"""{t("Glycosport porta la glucosa de la teva bomba Medtronic al rellotge Garmin i la desa al costat de l'activitat, perquè vegis com respon a cada entrenament.",
           "Glycosport lleva la glucosa de tu bomba Medtronic al reloj Garmin y la guarda junto a la actividad, para que veas cómo responde en cada entrenamiento.",
           "Glycosport brings the glucose from your Medtronic pump to your Garmin watch and stores it next to your activity, so you can see how it responds to each workout.", "p")}"""
HERO_SUB = f"""{t("Per a iPhone i Android. Al rellotge Garmin, un Glance per consultar&#8209;la des de l'esfera i un Data Field per veure&#8209;la dins de l'activitat.",
           "Para iPhone y Android. En el reloj Garmin, un Glance para consultarla desde la esfera y un Data Field para verla dentro de la actividad.",
           "For iPhone and Android. On the Garmin watch, a Glance to check it from the watch face and a Data Field to see it inside your activity.", "p")}"""
HERO_TRUST = f"""<p class="trust">{icon(SHIELD)}
          <span>{t("<strong>Només llegeix. No controla mai la bomba.</strong> No calcula dosis: la bomba i les seves alarmes són sempre la referència. Un projecte personal: tinc diabetis tipus 1 i el faig servir quan entreno, amb la MiniMed&nbsp;780G i un Garmin Enduro&nbsp;3.",
             "<strong>Solo lee. Nunca controla la bomba.</strong> No calcula dosis: la bomba y sus alarmas son siempre la referencia. Un proyecto personal: tengo diabetes tipo 1 y lo uso cuando entreno, con la MiniMed&nbsp;780G y un Garmin Enduro&nbsp;3.",
             "<strong>Read only. It never controls the pump.</strong> It doesn't calculate doses: the pump and its alarms are always the reference. A personal project: I have type 1 diabetes and use it when I train, with a MiniMed&nbsp;780G and a Garmin Enduro&nbsp;3.")}</span></p>"""
HERO_JOIN = f"""<div class="download">
          {t("Descarrega-la", "Descárgala", "Download") if not missing else t("Aviat a les botigues", "Pronto en las tiendas", "Coming soon to the stores")}
          <div class="stores">
            {store_button("apple", "App Store", t("iPhone", "iPhone", "iPhone"), PHONE)}
            {store_button("google", "Google Play", t("Android", "Android", "Android"), PHONE)}
            {store_button("garmin", "Connect IQ", t("Rellotge Garmin", "Reloj Garmin", "Garmin watch"), WATCH)}
          </div>
          <div class="jump-slot" id="accessos"><nav class="jump">
            <a href="#rellotges">{t("<span class='full'>Rellotges compatibles</span><span class='short'>Rellotges</span>", "<span class='full'>Relojes compatibles</span><span class='short'>Relojes</span>", "<span class='full'>Compatible watches</span><span class='short'>Watches</span>")}</a>
            <a href="#guia">{t("Guia d'ús", "Guía de uso", "How to use it")}</a>
            <a href="#problemes">{t("Si alguna cosa no va", "Si algo no funciona", "<span class='full'>If something isn't working</span><span class='short'>Troubleshooting</span>")}</a>
          </nav></div>
        </div>"""
HERO_WATCH = f"""<div class="watch-stage">
        <div class="watch" id="watch" role="img">
          <div class="glance">
            <div class="name">GLYCOSPORT</div>
            <div class="value" id="w-value">128</div>
            <svg class="arrow" id="w-arrow" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 18 L18 6 M9 6 H18 V15" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>
            <div class="age" id="w-age"></div>
          </div>
        </div>
        <ul class="legend">
          <li><i style="--dot:#FFFFFF"></i>{t("En rang", "En rango", "In range")}</li>
          <li><i style="--dot:#FF5500"></i>{t("Per sobre", "Por encima", "Above")}</li>
          <li><i style="--dot:#FF0055"></i>{t("Per sota o &gt;250", "Por debajo o &gt;250", "Below or &gt;250")}</li>
          <li><span class="chip warn-chip">12 min</span>{t("lectura antiga", "lectura antigua", "old reading")}</li>
          <li><span class="chip">--</span>{t("cap lectura recent", "ninguna lectura reciente", "no recent reading")}</li>
        </ul>
      </div>"""
HERO_SESSION = f"""<figure class="session">
        <div class="session-head">
          {t("Exemple: una sortida de 60 minuts", "Ejemplo: una salida de 60 minutos", "Example: a 60-minute ride", "span", "title")}
          <span class="mini" id="s-mini" aria-hidden="true"></span>
          <span class="clock" id="s-clock">0 min</span>
        </div>
        {t("Arrossega sobre la corba per veure el rellotge a cada minut.", "Arrastra sobre la curva para ver el reloj en cada minuto.", "Drag across the curve to see the watch at each minute.", "p", "hint")}
        <div class="plot" id="plot">
          <svg viewBox="0 0 1000 240" preserveAspectRatio="none" aria-hidden="true">
            <defs><linearGradient id="g-range" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1000" y2="0"></linearGradient></defs>
            <rect id="p-band" x="0" width="1000" fill="var(--band)"></rect>
            <path id="p-terrain" fill="var(--terrain)"></path>
            <rect id="p-gap" y="0" height="240" fill="var(--gap)"></rect>
            <line id="p-carbs" y1="0" y2="240" stroke="var(--ink)" stroke-width="1.5" stroke-dasharray="5 4" vector-effect="non-scaling-stroke"></line>
            <path id="p-glucose" fill="none" stroke="url(#g-range)" stroke-width="4" stroke-linejoin="round" stroke-linecap="round" vector-effect="non-scaling-stroke"></path>
          </svg>
          <span class="thr" id="thr-high">180</span>
          <span class="thr" id="thr-low">70</span>
          <span class="gap-label" id="gap-label">{t("Sense dades noves", "Sin datos nuevos", "No new data")}</span>
          <span class="mark-label" id="carbs-label">{t("CH 20 g", "HC 20 g", "Carbs 20 g")}</span>
          <span class="tick" style="left:2.4%">0</span><span class="tick" style="left:26.2%">15</span><span class="tick" style="left:50%">30</span><span class="tick" style="left:73.8%">45</span><span class="tick end" style="right:1.4%">60 min</span>
          <div class="cursor" id="s-cursor"></div>
          <div class="read" id="s-read"></div>
          <div class="dot" id="s-dot"></div>
          <input type="range" id="scrub" min="0" max="60" step="1" value="0" aria-label="Minut de la sortida d'exemple">
        </div>
        <button type="button" class="replay" id="replay" data-playing="true"><span class="if-play">{t("Atura", "Detén", "Pause")}</span><span class="if-stop">{t("Torna-la a reproduir", "Vuelve a reproducirla", "Play it again")}</span></button>
        <figcaption class="session-foot">
          <span class="keys">
            <span><b style="--k:var(--ink)"></b>{t("Glucosa", "Glucosa", "Glucose")}</span>
            <span><b class="area" style="--k:var(--band)"></b>{t("Franja 70-180", "Rango 70-180", "Range 70-180")}</span>
            <span><b class="area" style="--k:var(--terrain)"></b>{t("Desnivell", "Desnivel", "Elevation")}</span>
            <span><b class="ring"></b>{t("Lectura que veu el rellotge", "Lectura que ve el reloj", "Reading the watch shows")}</span>
            <span><b class="dash"></b>{t("Anotació de CH", "Anotación de HC", "Carb entry")}</span>
            <span><b class="area" style="--k:var(--gap); box-shadow: inset 0 0 0 1px var(--line)"></b>{t("Sense dades noves", "Sin datos nuevos", "No new data")}</span>
          </span>
          {t("Al tram gris no arriba cap lectura nova: el rellotge no ho amaga, l'antiguitat es posa groga i després surt «&#8209;&#8209;». Mentrestant, les alarmes de la bomba i del sensor continuen funcionant: el rellotge és un mirall, no una alarma.",
             "En el tramo gris no llega ninguna lectura nueva: el reloj no lo oculta, la antigüedad se pone amarilla y después sale «&#8209;&#8209;». Mientras tanto, las alarmas de la bomba y del sensor siguen funcionando: el reloj es un espejo, no una alarma.",
             "In the grey stretch no new reading arrives: the watch doesn't hide it, the age turns yellow and then shows «&#8209;&#8209;». Meanwhile the pump and sensor alarms keep working: the watch is a mirror, not an alarm.")}
        </figcaption>
      </figure>"""


HTML = f"""<title>Glycosport</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Sans:ital,wght@0,400;0,500;0,600;1,400&family=IBM+Plex+Sans+Condensed:ital,wght@0,500;0,600;0,700;1,600;1,700&display=swap">
<style>
/* Layout: one left-aligned column; the hero pairs the promise with a live watch glance that shows the colour rules,
   then the data path, features, compatibility and a stepped guide. Light by choice (the brief: no black page);
   the only dark surfaces are the watch faces, as on the real device. */
:root {{
  --paper: #F4F6F3;      /* page: a cool, slightly green white, not cream */
  --surface: #FFFFFF;
  --line: #DCE2DC;
  --ink: #17211C;        /* the app's dark green, as text */
  --muted: #56625B;
  --clay: #A9603C;       /* app accent, deepened to read as text on white */
  --clay-soft: #F3E6DE;
  --link: #9A5434;       /* clay for running-text links: 4.5:1+ on paper and white */
  --go: #2F8F4E;         /* app switch green */
  --face: #0E1311;       /* watch face, as in the app */
  --face-ink: #FFFFFF;
  --high: #FF5500;       /* the watch's own range colours */
  --critical: #FF0055;
  --carbs: #C2410C;
  --insulin: #6D28D9;
  --glucose: #2B8AC0;
  --high-ink: #D9480F;   /* range colours redrawn to read on paper: in range is ink, not white */
  --low-ink: #D1004A;
  --band: rgba(47, 143, 78, .09);
  --terrain: #E7E2D9;
  --gap: rgba(23, 33, 28, .07);
  --font-body: "IBM Plex Sans", -apple-system, "Segoe UI", Roboto, sans-serif;
  --font-display: "IBM Plex Sans Condensed", "IBM Plex Sans", "Arial Narrow", sans-serif;
  color-scheme: light;
}}
* {{ box-sizing: border-box; }}
body {{ background: var(--paper); color: var(--ink); font-family: var(--font-body); font-size: 17px; line-height: 1.6; margin: 0; }}
body:not([data-lang]) .l:not(.l-ca), body[data-lang="ca"] .l:not(.l-ca), body[data-lang="es"] .l:not(.l-es), body[data-lang="en"] .l:not(.l-en) {{ display: none !important; }}
a {{ color: var(--link); text-underline-offset: 3px; }}
::selection {{ background: var(--clay-soft); color: var(--ink); }}
html {{ scrollbar-color: #B9C2BC transparent; }}
:focus-visible {{ outline: 3px solid var(--clay); outline-offset: 3px; border-radius: 4px; }}
.wrap {{ max-width: 68rem; margin: 0 auto; padding-inline: 20px; }}

/* Top bar */
.bar {{ display: flex; align-items: center; justify-content: space-between; gap: 16px; padding-block: 16px; }}
.brand {{ display: flex; align-items: center; gap: 12px; font-family: var(--font-display); font-weight: 600; font-size: 22px; letter-spacing: .01em; }}
.logo {{ width: 84px; aspect-ratio: 1002 / 780; background: var(--ink);
  -webkit-mask: {LOGO} center / contain no-repeat; mask: {LOGO} center / contain no-repeat; }}
.langs {{ display: flex; gap: 4px; background: var(--surface); border: 1px solid var(--line); border-radius: 999px; padding: 3px; }}
.langs button {{ font: 500 14px var(--font-body); color: var(--muted); background: none; border: 0; border-radius: 999px; padding: 5px 12px; cursor: pointer; }}
.langs button[aria-pressed="true"] {{ background: var(--ink); color: var(--paper); }}
.langs button {{ position: relative; }}
.langs button::after {{ content: ""; position: absolute; inset: -9px -2px; }}   /* 44 px touch target, same look */

/* Hero */
.hero {{ display: grid; grid-template-columns: minmax(0, 1.15fr) minmax(0, .85fr); gap: 40px 48px; align-items: center; padding-block: 32px 72px; }}
.hero h1 {{ font-family: var(--font-display); font-weight: 700; font-style: italic; font-size: clamp(2.6rem, 6.4vw, 4.75rem); line-height: .98; letter-spacing: -.02em; margin: 0 0 24px; text-wrap: balance; }}
.hero p {{ font-size: 19px; color: var(--muted); max-width: 34rem; margin: 0 0 16px; }}
.status {{ display: inline-flex; gap: 8px; align-items: center; font-size: 14px; color: var(--ink); background: var(--clay-soft); border-radius: 999px; padding: 4px 16px 4px 12px; margin-top: 12px; }}
.status::before {{ content: ""; width: 8px; height: 8px; border-radius: 50%; background: var(--clay); }}

/* The watch: a round face with the real glance */
.watch-stage {{ display: flex; flex-direction: column; align-items: center; gap: 24px; }}
.watch {{ position: relative; width: min(100%, 330px); aspect-ratio: 1; border-radius: 50%; background: var(--face);
  box-shadow: 0 0 0 14px #2A302D, 0 0 0 16px #8A918C, 0 30px 60px -20px rgba(23, 33, 28, .45);
  display: grid; place-items: center; color: var(--face-ink); margin: 16px; }}
.glance {{ width: 74%; display: grid; grid-template-columns: 1fr auto; row-gap: 8px; align-items: center; }}
.glance .name {{ grid-column: 1 / -1; font: 600 15px var(--font-display); letter-spacing: .04em; color: #A7AFA6; }}
.glance .value {{ font: 700 clamp(64px, 19vw, 92px)/1 var(--font-display); letter-spacing: -.02em; color: var(--v, #fff); }}
.glance .arrow {{ width: 52px; height: 52px; color: var(--v, #fff); transition: transform .3s; }}
.glance .age {{ grid-column: 1 / -1; font: 500 17px var(--font-display); color: var(--a, #fff); min-height: 2.6em; }}
.legend {{ display: flex; flex-wrap: wrap; justify-content: center; gap: 8px 16px; font-size: 14px; color: var(--muted); margin: 0; padding: 0; list-style: none; }}
.legend li {{ display: inline-flex; gap: 7px; align-items: center; }}
.legend i {{ width: 10px; height: 10px; border-radius: 50%; background: var(--dot); box-shadow: 0 0 0 1px #8A918C; }}

/* The session: a 60-minute example ride the watch follows minute by minute */
.session {{ grid-column: 1 / -1; margin: 8px 0 0; }}
.session-head {{ display: flex; justify-content: space-between; align-items: baseline; gap: 12px; margin-bottom: 12px; }}
.session-head .title {{ font: 600 16px var(--font-body); }}
.session-head .clock {{ font: italic 700 1.6rem/1 var(--font-display); font-variant-numeric: tabular-nums; color: var(--ink); }}
.plot {{ position: relative; height: clamp(190px, 26vw, 260px); background: var(--surface); border: 1px solid var(--line); border-radius: 18px; cursor: ew-resize; touch-action: pan-y; }}
.plot:has(input:focus-visible) {{ outline: 3px solid var(--clay); outline-offset: 3px; }}
.plot svg {{ position: absolute; inset: 0; width: 100%; height: 100%; display: block; clip-path: inset(0 round 17px); }}
.plot input {{ position: absolute; inset: 0; width: 100%; height: 100%; margin: 0; opacity: 0; cursor: ew-resize; }}
.plot .tick, .plot .thr, .plot .mark-label {{ position: absolute; font-size: 12px; color: var(--muted); pointer-events: none; font-variant-numeric: tabular-nums; }}
.plot .tick {{ bottom: 6px; transform: translateX(-50%); }}
.plot .tick.end {{ transform: none; }}
.plot .thr {{ right: 12px; transform: translateY(-50%); }}   /* right edge: the ride starts above 180 on the left */
.plot .mark-label {{ top: 10px; transform: translateX(6px); color: var(--ink); font-weight: 600; font-size: 13px; }}
.plot .gap-label {{ position: absolute; top: 10px; transform: translateX(-50%); font-size: 12px; color: var(--muted); pointer-events: none; white-space: nowrap; }}
.glance .saved {{ display: block; color: #FF8A5C; }}
.cursor {{ position: absolute; top: 0; bottom: 0; width: 2px; margin-left: -1px; background: var(--ink); opacity: .55; pointer-events: none; }}
.dot {{ position: absolute; width: 16px; height: 16px; margin: -8px 0 0 -8px; border-radius: 50%; background: var(--dotc, var(--ink)); box-shadow: 0 0 0 4px var(--surface), 0 2px 8px rgba(23,33,28,.35); pointer-events: none; }}
.replay {{ font: 500 13px var(--font-body); color: var(--ink); background: var(--surface); border: 1px solid var(--line); border-radius: 8px; padding: 4px 12px; cursor: pointer; }}
.replay:hover {{ border-color: #8A918C; }}
.replay {{ position: relative; margin-top: 12px; }}
.replay::after {{ content: ""; position: absolute; inset: -10px -4px; }}
.replay[data-playing="true"] .if-stop, .replay[data-playing="false"] .if-play {{ display: none; }}
.read {{ position: absolute; width: 12px; height: 12px; margin: -6px 0 0 -6px; border-radius: 50%; border: 2px solid var(--ink);
  background: var(--surface); pointer-events: none; }}
.read[hidden] {{ display: none; }}
.keys b.ring {{ width: 10px; height: 10px; border-radius: 50%; border: 2px solid var(--ink); background: var(--surface); }}
.mini {{ display: none; font-size: 15px; font-variant-numeric: tabular-nums; }}
.mini b {{ font: 700 1.3rem/1 var(--font-display); }}
.hint {{ margin: -4px 0 12px; font-size: 14px; color: var(--muted); }}
.legend .chip {{ font-size: 12px; padding: 1px 8px; }}
.session-foot {{ display: flex; flex-wrap: wrap; justify-content: space-between; gap: 8px 20px; margin-top: 12px; font-size: 14px; color: var(--muted); }}
.keys {{ display: flex; flex-wrap: wrap; gap: 8px 16px; }}
.keys span {{ display: inline-flex; align-items: center; gap: 7px; }}
.keys b {{ display: inline-block; width: 18px; height: 3px; border-radius: 2px; background: var(--k); }}
.keys b.dash {{ background: repeating-linear-gradient(90deg, var(--ink) 0 5px, transparent 5px 9px); height: 2px; }}
.keys b.area {{ height: 10px; border-radius: 2px; }}

/* Sections */
section {{ padding-block: 64px; border-top: 1px solid var(--line); }}
h2 {{ font-family: var(--font-display); font-weight: 700; font-size: clamp(1.8rem, 3.6vw, 2.5rem); line-height: 1.1; margin: 0 0 16px; text-wrap: balance; }}
h3 {{ font-family: var(--font-display); font-weight: 600; font-size: 1.35rem; line-height: 1.2; margin: 0 0 8px; }}
.lead {{ color: var(--muted); max-width: 40rem; margin: 0 0 36px; font-size: 18px; }}
.prose {{ max-width: 40rem; }}
.prose p {{ margin: 0 0 12px; }}

/* Data path, drawn as a route: stations on a line */
.paths {{ display: grid; gap: 32px; }}
.path h3 {{ margin-bottom: 16px; }}
.chain {{ list-style: none; margin: 0; padding: 0; display: flex; }}
.chain li {{ flex: 1 1 0; min-width: 0; position: relative; padding: 32px 16px 0 0; font-weight: 600; line-height: 1.3; }}
.chain li small {{ display: block; font-weight: 400; color: var(--muted); font-size: 13px; margin-top: 2px; }}
.chain li::before {{ content: ""; position: absolute; top: 5px; left: 0; width: 16px; height: 16px; border-radius: 50%; background: var(--paper); border: 3px solid var(--clay); z-index: 1; box-sizing: border-box; }}
.chain li:not(:last-child)::after {{ content: ""; position: absolute; top: 11px; left: 16px; right: 0; height: 4px; background: var(--clay); }}
.chain li.slow:not(:last-child)::after {{ background: repeating-linear-gradient(90deg, var(--clay) 0 10px, transparent 10px 16px); }}
.chain li.app::before {{ width: 24px; height: 24px; top: 1px; left: -4px; background: var(--ink); border-color: var(--ink); box-shadow: 0 0 0 4px var(--paper), 0 0 0 6px var(--ink); }}
.chain li:last-child::before {{ background: var(--clay); }}
.path p {{ color: var(--muted); max-width: 33rem; margin: 16px 0 0; }}

/* Features */
.features {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(17rem, 1fr)); gap: 32px 40px; }}
.feature {{ min-width: 0; }}
.feature p {{ margin: 0; color: var(--muted); max-width: 36rem; }}

/* Compatibility */
.compat {{ display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.4fr); gap: 40px; }}
.need {{ list-style: none; padding: 0; margin: 0; display: grid; gap: 16px; align-self: start; align-content: start; }}
.need li {{ padding-left: 24px; position: relative; }}
.need li::before {{ content: ""; position: absolute; left: 4px; top: .65em; width: 6px; height: 6px; border-radius: 50%; background: var(--ink); }}
.need strong {{ display: block; }}
.need span.sub {{ color: var(--muted); font-size: 15px; }}
.watches {{ scroll-margin-top: 24px; }}
.watches {{ background: var(--surface); border: 1px solid var(--line); border-radius: 16px; padding: 24px 24px; }}
.watches > h3 {{ margin-bottom: 4px; }}
.watches > p {{ color: var(--muted); margin: 0 0 16px; font-size: 15px; }}
.families {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(13rem, 1fr)); gap: 16px 24px; }}
.models summary {{ cursor: pointer; font-weight: 600; padding-block: 12px; list-style: none; }}
.models summary::-webkit-details-marker {{ display: none; }}
.models summary::before {{ content: "+"; display: inline-block; width: 1.1em; color: var(--clay); font-weight: 700; }}
.models[open] summary::before {{ content: "−"; }}
.models summary > span:last-child {{ display: block; font-weight: 400; color: var(--muted); font-size: 15px; padding-left: 1.1em; }}
.models[open] summary {{ margin-bottom: 12px; }}
.family h4 {{ margin: 0 0 4px; font: 600 15px var(--font-body); color: var(--clay); }}
.family ul {{ list-style: none; margin: 0; padding: 0; font-size: 15px; }}
.watches .planned {{ margin: 16px 0 0; padding-top: 16px; border-top: 1px solid var(--line); color: var(--muted); font-size: 15px; }}

/* Guide */
.steps {{ list-style: none; counter-reset: step; padding: 0; margin: 0 0 48px; display: grid; gap: 16px; max-width: 36rem; }}
.steps > li {{ counter-increment: step; display: grid; grid-template-columns: 2.2rem minmax(0, 1fr); gap: 16px; }}
.steps > li::before {{ content: counter(step); font: 600 1.3rem/1.6rem var(--font-display); color: var(--clay); border-bottom: 2px solid var(--clay); height: 1.8rem; text-align: center; }}
.steps strong {{ display: block; }}
.guide-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(min(19rem, 100%), 1fr)); gap: 44px 48px; }}
.guide-grid > div {{ min-width: 0; }}
.guide-grid ul {{ padding-left: 1.1em; margin: 8px 0 0; }}
.guide-grid li {{ margin-bottom: 8px; }}
.warn {{ background: var(--clay-soft); border-radius: 18px; padding: 24px 24px; max-width: 44rem; margin: 0 0 48px; display: grid; grid-template-columns: 40px minmax(0, 1fr); gap: 4px 16px; }}
.warn svg {{ grid-row: 1 / span 3; width: 40px; height: 40px; color: var(--clay); }}
.warn h3 {{ margin-bottom: 8px; }}
.warn p {{ margin: 0 0 8px; }}

/* Data field tap zones */
.zones {{ display: grid; gap: 12px; margin: 16px 0 12px; max-width: 24rem; }}
.zone-row {{ display: grid; gap: 4px; background: var(--face); border-radius: 12px; padding: 4px; color: #fff; font: 600 15px var(--font-display); }}
.zone-row.two {{ grid-template-columns: 1fr 1fr; }}
.zone-row.three {{ grid-template-columns: 1fr 1fr 1fr; }}
.zone-row div {{ border: 1px dashed rgba(255, 255, 255, .35); border-radius: 8px; padding: 12px 8px; text-align: center; }}
.zone-row .c {{ color: #FF8A5C; }}
.zone-row .i {{ color: #C3A6FF; }}
.trouble h2 {{ margin-bottom: 4px; }}
.trouble-lead {{ color: var(--muted); margin: 0 0 16px; }}
.trouble dl {{ margin: 0; border-top: 1px solid var(--line); }}
.trouble-row {{ display: grid; grid-template-columns: minmax(0, 2fr) minmax(0, 3fr); gap: 8px 32px; padding-block: 16px; border-bottom: 1px solid var(--line); }}
.trouble dt {{ font-weight: 600; }}
.trouble dd {{ margin: 0; color: var(--muted); max-width: 33rem; }}
.chip {{ display: inline-block; font: 600 13px/1.4 var(--font-display); letter-spacing: .02em; color: #FFFFFF; background: var(--face);
  border-radius: 6px; padding: 2px 8px; margin-block: 2px; }}
.warn-chip {{ color: #E8C547; }}
.trouble-foot {{ color: var(--ink); margin: 24px 0 0; max-width: 40rem; }}
@media (max-width: 760px) {{ .trouble-row {{ grid-template-columns: minmax(0, 1fr); }} }}
.zone-caption {{ font-size: 14px; color: var(--muted); max-width: 33rem; }}

.disclaimer {{ background: var(--clay-soft); border-radius: 16px; padding: 24px 24px; max-width: 48rem; margin-inline: auto; }}
.disclaimer p {{ margin: 0; max-width: 33rem; }}
footer {{ border-top: 1px solid var(--line); padding-block: 32px 48px; color: var(--muted); font-size: 15px; display: flex; flex-wrap: wrap; gap: 8px 28px; justify-content: space-between; }}
.mail {{ color: var(--ink); font-weight: 600; text-decoration-color: var(--clay); text-underline-offset: 3px; overflow-wrap: anywhere; }}
.join {{ display: grid; gap: 12px; justify-items: start; margin-top: 12px; }}
.trust {{ display: flex; gap: 12px; align-items: flex-start; margin: 4px 0 0; font-size: 16px; color: var(--ink); max-width: 38rem; }}
.trust strong {{ display: block; font-size: 18px; }}
.trust svg {{ width: 20px; height: 20px; flex: none; margin-top: 2px; color: var(--go); }}
.download {{ display: grid; gap: 12px; justify-items: start; margin-top: 16px; font-weight: 600; }}
.stores {{ display: flex; flex-wrap: wrap; gap: 12px; }}
.store {{ display: inline-flex; align-items: center; gap: 12px; min-height: 48px; padding: 8px 16px 8px 12px; border-radius: 8px;
  background: var(--ink); color: var(--paper); text-decoration: none; font: 600 16px/1.15 var(--font-body); }}
.store small {{ display: block; font-size: 12px; font-weight: 500; opacity: .8; }}
.store svg {{ width: 24px; height: 24px; flex: none; }}
a.store {{ transition: background-color .15s ease, transform .1s ease; }}
a.store:hover {{ background: #2C3A33; }}
a.store:active {{ transform: scale(.98); }}
.store.soon {{ cursor: default; opacity: .55; }}
.jump {{ display: flex; flex-wrap: wrap; gap: 0 16px; font-weight: 500; font-size: 14px; }}
.jump a {{ color: var(--muted); text-decoration-color: #8A918C; text-underline-offset: 4px; padding-block: 12px; }}
.jump a:hover {{ color: var(--ink); text-decoration-color: var(--clay); }}
@media (max-width: 560px) {{
  .stores {{ display: grid; grid-template-columns: 1fr 1fr; width: 100%; }}
  .store:last-child {{ grid-column: 1 / -1; }}
  .store {{ justify-content: center; }}
}}
section {{ scroll-margin-top: 24px; }}
@media (min-width: 1024px) {{
  .hero {{ grid-template-columns: minmax(0, 340px) minmax(0, 1fr); }}
  .hero > div:first-child {{ grid-column: 1 / -1; }}
  .hero .session {{ grid-column: auto; margin: 0; }}
}}
.join p {{ margin: 0; font-size: 16px; color: var(--ink); max-width: 34rem; }}
.copy {{ font: 500 13px var(--font-body); color: var(--muted); background: var(--surface); border: 1px solid var(--line); border-radius: 6px;
  padding: 4px 12px; margin-left: 8px; cursor: pointer; vertical-align: 1px; }}
.copy:hover {{ color: var(--ink); border-color: #B9C2BC; }}
footer a {{ color: var(--ink); }}
footer a, .copy, a.mail {{ position: relative; }}
footer a::after, .copy::after, a.mail::after {{ content: ""; position: absolute; inset: -12px -4px; }}   /* ≥44 px touch areas */
.sr-only {{ position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }}

@media (max-width: 760px) {{
  .hero {{ grid-template-columns: minmax(0, 1fr); padding-block: 16px 48px; gap: 28px; }}
  .compat {{ grid-template-columns: minmax(0, 1fr); }}
  section {{ padding-block: 48px; }}
  .watch {{ width: min(76vw, 280px); }}
  .chain {{ flex-direction: column; }}
  .chain li {{ padding: 0 0 20px 32px; }}
  .chain li::before {{ top: 2px; }}
  .chain li.app::before {{ top: -2px; left: -4px; }}
  .chain li:not(:last-child)::after {{ top: 16px; left: 6px; right: auto; bottom: -2px; width: 4px; height: auto; }}
  .chain li.slow:not(:last-child)::after {{ background: repeating-linear-gradient(180deg, var(--clay) 0 10px, transparent 10px 16px); }}
  .session-head .clock {{ font-size: 1.3rem; }}
  .plot .gap-label {{ display: none; }}   /* the legend below names the shaded stretch */
}}
@media (prefers-reduced-motion: reduce) {{ * {{ transition: none !important; }} }}
</style>

<div class="wrap">
  <header class="bar" id="inici">
    <div class="brand"><span class="logo" role="img" aria-label="Glycosport"></span></div>
    <div class="langs" role="group" aria-label="Idioma">
      <button type="button" data-set="ca" lang="ca" aria-label="Català" aria-pressed="true">CA</button>
      <button type="button" data-set="es" lang="es" aria-label="Español" aria-pressed="false">ES</button>
      <button type="button" data-set="en" lang="en" aria-label="English" aria-pressed="false">EN</button>
    </div>
  </header>

  <main>
    <div class="hero">
      <div>
        {HERO_H1}
        {HERO_INTRO}
        {HERO_SUB}
        {HERO_TRUST}
        {HERO_JOIN}
      </div>
      {HERO_WATCH}
      {HERO_SESSION}
    </div>

    <section id="com-funciona">
      <h2>{t("Com arriba la glucosa al rellotge", "Cómo llega la glucosa al reloj", "How glucose reaches your watch")}</h2>
      {t("Glycosport només llegeix. Agafa la dada que ja publica MiniMed Mobile i la passa al rellotge a través de Garmin Connect.",
         "Glycosport solo lee. Toma el dato que ya publica MiniMed Mobile y lo pasa al reloj a través de Garmin Connect.",
         "Glycosport only reads. It takes what MiniMed Mobile already publishes and passes it to the watch through Garmin Connect.", "p", "lead")}
      <div class="paths">
        <div class="path">
          <h3>iPhone</h3>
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
          <h3>Android</h3>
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
      </div>
    </section>

    <section id="caracteristiques">
      <h2>{t("Què fa", "Qué hace", "What it does")}</h2>
      {t("Pensat per mirar-ho d'un cop d'ull durant l'esforç i analitzar-ho amb calma després. En català, castellà i anglès, amb la glucosa en mg/dL o mmol/L.",
         "Pensado para mirarlo de un vistazo durante el esfuerzo y analizarlo con calma después. En catalán, castellano e inglés, con la glucosa en mg/dL o mmol/L.",
         "Built to be read at a glance during effort and studied calmly afterwards. In Catalan, Spanish and English, with glucose in mg/dL or mmol/L.", "p", "lead")}
      <div class="features">
        <div class="feature">{icon(RUN, "ficon")}<h3>Data Field</h3>{t(
          "La glucosa, la tendència i l'antiguitat dins la pantalla de l'activitat, renovades cada 2 minuts, amb l'objectiu temporal de la bomba si està actiu. Anota hidrats i insulina amb tres tocs sense aturar-te: si el telèfon no és a prop, el rellotge ho guarda i ho envia després.",
          "La glucosa, la tendencia y la antigüedad dentro de la pantalla de la actividad, renovadas cada 2 minutos, con el objetivo temporal de la bomba si está activo. Anota hidratos e insulina con tres toques sin parar: si el teléfono no está cerca, el reloj lo guarda y lo envía después.",
          "Glucose, trend and age inside your activity screen, refreshed every 2 minutes, plus the pump's temporary target when it is on. Log carbs and insulin in three taps without stopping: if the phone is out of reach, the watch keeps the entry and sends it later.", "p")}</div>
        <div class="feature">{icon(WATCH, "ficon")}<h3>Glance</h3>{t(
          "Consulta ràpida des de l'esfera, sense començar cap activitat. Cada cop que l'obres demana la lectura al telèfon. Toca'l per veure glucosa, mètriques, bomba i sensor.",
          "Consulta rápida desde la esfera, sin empezar ninguna actividad. Cada vez que lo abres pide la lectura al teléfono. Tócalo para ver glucosa, métricas, bomba y sensor.",
          "A quick look from the watch face, no activity needed. Each time you open it, it asks the phone for the reading. Tap it for glucose, metrics, pump and sensor.", "p")}</div>
        <div class="feature">{icon(CHART, "ficon")}<h3>{t("Sessions", "Sesiones", "Sessions")}</h3>{t(
          "Cada activitat queda desada amb freqüència cardíaca, ritme, desnivell i glucosa, la resposta fins a una hora després i les anotacions. Pots comparar fins a 3 sessions.",
          "Cada actividad queda guardada con frecuencia cardiaca, ritmo, desnivel y glucosa, la respuesta hasta una hora después y las anotaciones. Puedes comparar hasta 3 sesiones.",
          "Every activity is stored with heart rate, pace, elevation and glucose, the response up to an hour later, and your entries. Compare up to 3 sessions.", "p")}</div>
        <div class="feature">{icon(LOCK, "ficon")}<h3>{t("Les teves dades, al teu telèfon", "Tus datos, en tu teléfono", "Your data stays on your phone")}</h3>{t(
          "Glycosport no té servidor propi. A l'iPhone, l'inici de sessió de CareLink es guarda al Clauer del telèfon i només es fa servir per connectar amb Medtronic. Pots exportar les sessions en JSON o CSV, importar-les en un altre telèfon, afegir la variabilitat cardíaca (HRV) del fitxer FIT de l'activitat i, a l'iPhone, desar-ho a Apple Salut.",
          "Glycosport no tiene servidor propio. En el iPhone, el inicio de sesión de CareLink se guarda en el Llavero del teléfono y solo se usa para conectar con Medtronic. Puedes exportar las sesiones en JSON o CSV, importarlas en otro teléfono, añadir la variabilidad cardiaca (HRV) del archivo FIT de la actividad y, en el iPhone, guardarlo en Apple Salud.",
          "Glycosport has no server of its own. On iPhone, your CareLink sign-in is kept in the phone's Keychain and only used to connect to Medtronic. Export sessions as JSON or CSV, import them on another phone, add heart rate variability (HRV) from the activity's FIT file and, on iPhone, save to Apple Health.", "p")}</div>
      </div>
    </section>

    <section id="app" class="app-show" data-platform="ios">
      <h2 id="app-title">{t("L'app, al telèfon", "La app, en el teléfono", "The app, on your phone")}</h2>
      {t("Toca Ara, Sessions o Ajustos i desplaça la pantalla. A Sessions, obre la sortida.",
         "Toca Ahora, Sesiones o Ajustes y desplaza la pantalla. En Sesiones, abre la salida.",
         "Tap Now, Sessions or Settings and scroll the screen. In Sessions, open the workout.", "p", "lead")}
      <div class="os-pick app-pick" role="group" aria-labelledby="app-title">
        <button type="button" data-platform="ios" aria-pressed="true">iPhone</button>
        <button type="button" data-platform="android" aria-pressed="false">Android</button>
      </div>
      {phone("ios")}
      {phone("android")}
      {t("Captures de l'app amb dades de demostració.", "Capturas de la app con datos de demostración.", "App screens with demo data.", "p", "app-note")}
    </section>

    <section id="compatibilitat">
      <h2>{t("Què necessites", "Qué necesitas", "What you need")}</h2>
      <div class="compat">
        <ul class="need">
          <li><strong>{t("Bomba Medtronic amb MiniMed Mobile", "Bomba Medtronic con MiniMed Mobile", "Medtronic pump with MiniMed Mobile")}</strong><span class="sub">{t("provat amb la MiniMed 780G; a l'iPhone hauria de servir qualsevol sistema que pugi dades a CareLink", "probado con la MiniMed 780G; en el iPhone debería servir cualquier sistema que suba datos a CareLink", "tested with the MiniMed 780G; on iPhone any system that uploads to CareLink should work")}</span></li>
          <li><strong>{t("Un telèfon: iPhone o Android", "Un teléfono: iPhone o Android", "One phone: iPhone or Android")}</strong><span class="sub">{t("<span class='os-line os-ios'><b>iPhone:</b> iOS 18.2 o posterior i un compte de CareLink on MiniMed Mobile pugi les dades.</span><span class='os-line os-android'><b>Android:</b> 8.0 o posterior, amb MiniMed Mobile al mateix telèfon.</span>",
                    "<span class='os-line os-ios'><b>iPhone:</b> iOS 18.2 o posterior y una cuenta de CareLink donde MiniMed Mobile suba los datos.</span><span class='os-line os-android'><b>Android:</b> 8.0 o posterior, con MiniMed Mobile en el mismo teléfono.</span>",
                    "<span class='os-line os-ios'><b>iPhone:</b> iOS 18.2 or later and a CareLink account that MiniMed Mobile uploads to.</span><span class='os-line os-android'><b>Android:</b> 8.0 or later, with MiniMed Mobile on the same phone.</span>")}</span></li>
          <li><strong>Garmin Connect</strong><span class="sub">{t("al telèfon, amb el rellotge aparellat", "en el teléfono, con el reloj emparejado", "on the phone, with your watch paired")}</span></li>
        </ul>
        <div class="watches" id="rellotges">
          <h3>{t("Rellotges Garmin compatibles", "Relojes Garmin compatibles", "Compatible Garmin watches")}</h3>
          {t("El Glance i el Data Field funcionen en aquests 29 models.", "El Glance y el Data Field funcionan en estos 29 modelos.", "The Glance and the Data Field run on these 29 models.", "p")}
          <details class="models">
            <summary>{t("Veure els 29 models", "Ver los 29 modelos", "See the 29 models")} <span>Enduro, fēnix, epix, Forerunner, Instinct 3 AMOLED, Venu 3</span></summary>
            <div class="families">{watch_list()}</div>
          </details>
          {t("Previst: rellotges Suunto i COROS. Estem estudiant si s'hi pot fer l'equivalent del Glance i del Data Field.",
             "Previsto: relojes Suunto y COROS. Estamos estudiando si se puede hacer el equivalente del Glance y del Data Field.",
             "Planned: Suunto and COROS watches. We are looking into whether an equivalent of the Glance and Data Field is possible.", "p", "planned")}
        </div>
      </div>
    </section>

    <section id="guia">
      <h2>{t("Guia d'ús", "Guía de uso", "How to use it")}</h2>
      {t("Primera configuració, en sis passos.", "Primera configuración, en seis pasos.", "First-time setup, in six steps.", "p", "lead")}
      <div class="os-pick" id="os-pick" role="group" aria-labelledby="os-label" hidden>
        <span id="os-label">{t("El teu telèfon:", "Tu teléfono:", "Your phone:")}</span>
        <button type="button" data-os="ios" aria-pressed="false">iPhone</button>
        <button type="button" data-os="android" aria-pressed="false">Android</button>
        <button type="button" data-os="" aria-pressed="true">{t("Tots dos", "Los dos", "Both")}</button>
      </div>
      <ol class="steps">
        <li><div>{t("<strong>Instal·la l'app Glycosport</strong> des de l'App Store (iPhone) o Google Play (Android).",
                    "<strong>Instala la app Glycosport</strong> desde la App Store (iPhone) o Google Play (Android).",
                    "<strong>Install the Glycosport app</strong> from the App Store (iPhone) or Google Play (Android).")}</div></li>
        <li><div>{t("<strong>Aparella el rellotge a Garmin Connect.</strong>", "<strong>Empareja el reloj en Garmin Connect.</strong>", "<strong>Pair your watch in Garmin Connect.</strong>")}</div></li>
        <li><div>{t("<strong>Instal·la el Glance i el Data Field</strong> des de la botiga Connect IQ (a l'app Connect IQ o a Garmin Connect). Després afegeix el Data Field a una pantalla de dades de l'activitat que facis servir.",
                    "<strong>Instala el Glance y el Data Field</strong> desde la tienda Connect IQ (en la app Connect IQ o en Garmin Connect). Después añade el Data Field a una pantalla de datos de la actividad que uses.",
                    "<strong>Install the Glance and the Data Field</strong> from the Connect IQ store (in the Connect IQ app or Garmin Connect). Then add the Data Field to a data screen of the activity you use.")}</div></li>
        <li><div>{t("<strong>Connecta la font de dades.</strong><span class='os-line os-ios'><b>iPhone:</b> Ajustos → Connectar CareLink.</span><span class='os-line os-android'><b>Android:</b> Ajustos → Font de dades → Accés a les notificacions. En alguns mòbils cal excloure Glycosport de l'optimització de bateria.</span>",
                    "<strong>Conecta la fuente de datos.</strong><span class='os-line os-ios'><b>iPhone:</b> Ajustes → Conectar CareLink.</span><span class='os-line os-android'><b>Android:</b> Ajustes → Fuente de datos → Acceso a las notificaciones. En algunos móviles hay que excluir Glycosport de la optimización de batería.</span>",
                    "<strong>Connect the data source.</strong><span class='os-line os-ios'><b>iPhone:</b> Settings → Connect CareLink.</span><span class='os-line os-android'><b>Android:</b> Settings → Data source → Notification access. Some phones need Glycosport excluded from battery optimisation.</span>")}</div></li>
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
          {t("<ul><li>Cada activitat feta amb el Data Field apareix a la pestanya Sessions.</li><li>Les anotacions de CH (taronja) i insulina (violeta) surten com a línies a la gràfica.</li><li>Pots canviar el nom, afegir o esborrar anotacions, comparar sessions i importar la variabilitat cardíaca (HRV) del fitxer FIT de l'activitat.</li></ul>",
             "<ul><li>Cada actividad hecha con el Data Field aparece en la pestaña Sesiones.</li><li>Las anotaciones de HC (naranja) e insulina (violeta) salen como líneas en la gráfica.</li><li>Puedes cambiar el nombre, añadir o borrar anotaciones, comparar sesiones e importar la variabilidad cardiaca (HRV) del archivo FIT de la actividad.</li></ul>",
             "<ul><li>Every activity recorded with the Data Field shows up in the Sessions tab.</li><li>Carb (orange) and insulin (violet) entries appear as lines on the chart.</li><li>Rename, add or delete entries, compare sessions and import heart rate variability (HRV) from the activity's FIT file.</li></ul>", "div")}
        </details>
        <details class="more">
          <summary><h3>{t("Exportar i importar", "Exportar e importar", "Export and import")}</h3></summary>
          {t("<ul><li>Ajustos → Dades i exportació → Exportar sessions. Tria JSON complet (es pot tornar a importar) o CSV (per a fulls de càlcul).</li><li>Importar sessions (JSON) recupera una exportació, també d'un altre telèfon, sense duplicar res.</li><li>Els fitxers contenen glucosa i localització: comparteix-los només amb persones de confiança.</li></ul>",
             "<ul><li>Ajustes → Datos y exportación → Exportar sesiones. Elige JSON completo (se puede volver a importar) o CSV (para hojas de cálculo).</li><li>Importar sesiones (JSON) recupera una exportación, también de otro teléfono, sin duplicar nada.</li><li>Los archivos contienen glucosa y ubicación: compártelos solo con personas de confianza.</li></ul>",
             "<ul><li>Settings → Data and export → Export sessions. Choose full JSON (can be imported again) or CSV (for spreadsheets).</li><li>Import sessions (JSON) restores an export, also from another phone, without duplicates.</li><li>Files contain glucose and location: share them only with people you trust.</li></ul>", "div")}
        </details>
      </div>

    </section>

    <section class="trouble" id="problemes">
      <h2>{t("Si alguna cosa no va", "Si algo no funciona", "If something isn't working")}</h2>
      <p class="trouble-lead">{t("Què veus i què fer.", "Qué ves y qué hacer.", "What you see and what to do.")}</p>
      <dl>
        <div class="trouble-row"><dt>{t('<span class="chip">--</span> al Glance o <span class="chip">SENSE DADES</span> al Data Field', '<span class="chip">--</span> en el Glance o <span class="chip">SIN DATOS</span> en el Data Field', '<span class="chip">--</span> on the Glance or <span class="chip">NO DATA</span> on the Data Field')}</dt><dd>{t("No hi ha cap lectura de menys de 15 minuts, i el rellotge no en mostra una d'antiga. Mira si surt algun dels avisos d'aquí sota; si no, obre Glycosport al telèfon.", 'No hay ninguna lectura de menos de 15 minutos, y el reloj no muestra una antigua. Mira si sale alguno de los avisos de aquí abajo; si no, abre Glycosport en el teléfono.', "There is no reading newer than 15 minutes, and the watch won't show an old one. Check for one of the warnings below; if there is none, open Glycosport on the phone.")}</dd></div>
        <div class="trouble-row"><dt>{t('<span class="chip warn-chip">actualitzat fa 12 min</span> en groc', '<span class="chip warn-chip">actualizado hace 12 min</span> en amarillo', '<span class="chip warn-chip">updated 12 min ago</span> in yellow')}</dt><dd>{t("La lectura té més de 10 minuts. Pot passar un moment; si dura, és un dels casos d'aquí sota.", 'La lectura tiene más de 10 minutos. Puede pasar un momento; si dura, es uno de los casos de aquí abajo.', 'The reading is more than 10 minutes old. It can happen briefly; if it lasts, it is one of the cases below.')}</dd></div>
        <div class="trouble-row os-ios"><dt>{t('<span class="chip warn-chip">Sense dades servidor</span> (iPhone)', '<span class="chip warn-chip">Sin datos servidor</span> (iPhone)', '<span class="chip warn-chip">No server data</span> (iPhone)')}</dt><dd>{t('MiniMed Mobile fa estona que no puja dades a CareLink. Revisa MiniMed Mobile, la cobertura del telèfon i el Bluetooth de la bomba. Actualitzar Glycosport no ho arregla: CareLink no té cap lectura nova.', 'MiniMed Mobile hace rato que no sube datos a CareLink. Revisa MiniMed Mobile, la cobertura del teléfono y el Bluetooth de la bomba. Actualizar Glycosport no lo arregla: CareLink no tiene ninguna lectura nueva.', "MiniMed Mobile hasn't uploaded to CareLink for a while. Check MiniMed Mobile, the phone's signal and the pump's Bluetooth. Refreshing Glycosport won't help: CareLink has no new reading.")}</dd></div>
        <div class="trouble-row"><dt>{t('<span class="chip warn-chip">Obre Glycosport i comprova cobertura</span>', '<span class="chip warn-chip">Abre Glycosport y revisa cobertura</span>', '<span class="chip warn-chip">Open Glycosport and check signal</span>')}</dt><dd>{t("El telèfon fa més de 10 minuts que no respon. A l'iPhone, normalment és que Glycosport s'ha tancat: obre'l. Comprova també que el telèfon té Internet i que Garmin Connect està connectat al rellotge.", 'El teléfono lleva más de 10 minutos sin responder. En el iPhone, normalmente es que Glycosport se ha cerrado: ábrelo. Comprueba también que el teléfono tiene Internet y que Garmin Connect está conectado al reloj.', "The phone hasn't answered for over 10 minutes. On iPhone this usually means Glycosport was closed: open it. Also check that the phone has internet and that Garmin Connect is connected to the watch.")}</dd></div>
        <div class="trouble-row os-android"><dt>{t('A Android no arriba cap lectura', 'En Android no llega ninguna lectura', 'No readings on Android')}</dt><dd>{t("A Ajustos → Font de dades, comprova que Glycosport té l'accés a les notificacions i que MiniMed Mobile en mostra. En alguns mòbils cal treure Glycosport de l'optimització de bateria.", 'En Ajustes → Fuente de datos, comprueba que Glycosport tiene acceso a las notificaciones y que MiniMed Mobile las muestra. En algunos móviles hay que excluir Glycosport de la optimización de batería.', 'In Settings → Data source, check that Glycosport has notification access and that MiniMed Mobile shows its notification. Some phones need Glycosport excluded from battery optimisation.')}</dd></div>
        <div class="trouble-row os-ios"><dt>{t('La sessió de CareLink ha caducat (iPhone)', 'La sesión de CareLink ha caducado (iPhone)', 'The CareLink session has expired (iPhone)')}</dt><dd>{t('Torna-la a connectar a Ajustos → Connectar CareLink.', 'Vuelve a conectarla en Ajustes → Conectar CareLink.', 'Connect it again in Settings → Connect CareLink.')}</dd></div>
        <div class="trouble-row"><dt>{t("El Data Field no surt a l'activitat", 'El Data Field no sale en la actividad', "The Data Field isn't in the activity")}</dt><dd>{t("Afegeix-lo a una pantalla de dades a la configuració de l'activitat del rellotge. Si no és a la llista de camps, torna'l a instal·lar des de Connect IQ.", 'Añádelo a una pantalla de datos en la configuración de la actividad del reloj. Si no está en la lista de campos, vuelve a instalarlo desde Connect IQ.', "Add it to a data screen in the activity's settings on the watch. If it isn't in the list of fields, reinstall it from Connect IQ.")}</dd></div>
        <div class="trouble-row"><dt>{t('Les anotacions de CH o insulina no surten a la sessió', 'Las anotaciones de HC o insulina no salen en la sesión', 'Carb or insulin entries are missing from the session')}</dt><dd>{t('El rellotge les guarda i les envia quan el telèfon torna a ser a prop. Obre Glycosport amb el rellotge connectat i espera uns minuts.', 'El reloj las guarda y las envía cuando el teléfono vuelve a estar cerca. Abre Glycosport con el reloj conectado y espera unos minutos.', 'The watch keeps them and sends them when the phone is back in range. Open Glycosport with the watch connected and wait a few minutes.')}</dd></div>
        <div class="trouble-row os-ios"><dt>{t('Glycosport i MiniMed Mobile no coincideixen (iPhone)', 'Glycosport y MiniMed Mobile no coinciden (iPhone)', "Glycosport and MiniMed Mobile don't match (iPhone)")}</dt><dd>{t('És el retard normal de CareLink, uns 6 minuts: MiniMed Mobile va un valor per davant.', 'Es el retraso normal de CareLink, unos 6 minutos: MiniMed Mobile va un valor por delante.', "That's CareLink's normal delay, about 6 minutes: MiniMed Mobile is one value ahead.")}</dd></div>
      </dl>
      <p class="trouble-foot">{t("Si no ho resols, a l'iPhone ves a Ajustos → Sincronització → Registre, comparteix-lo i escriu a <a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>. El registre no conté valors de glucosa.",
                                 "Si no lo resuelves, en el iPhone ve a Ajustes → Sincronización → Registro, compártelo y escribe a <a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>. El registro no contiene valores de glucosa.",
                                 "If that doesn't fix it, on iPhone go to Settings → Sync → Log, share it and write to <a href='mailto:glycosport@yogaiabcn.org'>glycosport@yogaiabcn.org</a>. The log contains no glucose values.")}</p>
    </section>

    <section id="avis">
      <div class="disclaimer">{t(
        "Glycosport és informatiu i només de lectura. No controla la bomba, no calcula dosis i no substitueix les alarmes de MiniMed Mobile ni del sensor. La bomba i les seves alarmes són sempre la referència.",
        "Glycosport es informativo y solo de lectura. No controla la bomba, no calcula dosis y no sustituye las alarmas de MiniMed Mobile ni del sensor. La bomba y sus alarmas son siempre la referencia.",
        "Glycosport is informational and read only. It does not control the pump, calculate doses or replace MiniMed Mobile or sensor alarms. The pump and its alarms are always the reference.", "p")}</div>
      {t("Si el proves, m'agradarà saber com et va a les teves sortides: " + MAIL + ".",
         "Si lo pruebas, me gustará saber cómo te va en tus salidas: " + MAIL + ".",
         "If you try it, I'd love to hear how it goes on your rides and runs: " + MAIL + ".", "p", "closing")}
    </section>
  </main>

  <footer>
    <span>{t("Contacte", "Contacto", "Contact")}: <a class="mail" href="mailto:glycosport@yogaiabcn.org">glycosport@yogaiabcn.org</a>
      <button type="button" class="copy" data-copy="glycosport@yogaiabcn.org">{t("Copia", "Copia", "Copy")}</button></span>
    <a href="privacy-policy.html">{t("Política de privadesa", "Política de privacidad", "Privacy policy")}</a>
    <a href="cookies.html">{t("Política de cookies", "Política de cookies", "Cookie policy")}</a>
    <span>{t("MiniMed, CareLink i Garmin són marques dels seus propietaris. Glycosport no hi està afiliat.",
             "MiniMed, CareLink y Garmin son marcas de sus propietarios. Glycosport no está afiliado a ellos.",
             "MiniMed, CareLink and Garmin are trademarks of their owners. Glycosport is not affiliated with them.")}</span>
  </footer>
  <span class="sr-only" id="copy-status" aria-live="polite"></span>
  {policy_dialog("privacy", "privacy-policy.html", t("Política de privadesa", "Política de privacidad", "Privacy policy"), t("Darrera actualització: 29 de setembre de 2026", "Última actualización: 29 de septiembre de 2026", "Last updated: 29 September 2026"))}
  {policy_dialog("cookies", "cookies.html", t("Política de cookies", "Política de cookies", "Cookie policy"), t("Darrera actualització: 9 d'octubre de 2026", "Última actualización: 9 de octubre de 2026", "Last updated: 9 October 2026"))}
  <noscript><style>.watch-stage, .session {{ display: none !important; }}</style></noscript>
</div>

<script>
(() => {{
  const codes = ["ca", "es", "en"];
  const stored = (() => {{ try {{ return localStorage.getItem("glycosport-lang"); }} catch (e) {{ return null; }} }})();
  const fromHash = codes.find(c => location.hash === "#" + c);
  const fromBrowser = (navigator.language || "").slice(0, 2);
  let lang = fromHash || stored || (codes.includes(fromBrowser) ? fromBrowser : "ca");

  // Example ride: glucose every 5 min (mg/dL), elevation (m), a 20 g carb entry at minute 37.
  const G = [196, 188, 175, 160, 141, 120, 99, 81, 70, 66, 77, 95, 112];
  const E = [120, 135, 160, 190, 230, 265, 290, 300, 285, 250, 210, 170, 130];
  const CARBS_AT = 37;
  const $ = id => document.getElementById(id);
  const spline = (arr, m) => {{
    const i = Math.min(Math.floor(m / 5), arr.length - 2), u = m / 5 - i;
    const p0 = arr[Math.max(i - 1, 0)], p1 = arr[i], p2 = arr[i + 1], p3 = arr[Math.min(i + 2, arr.length - 1)];
    return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u);
  }};
  const X = m => 24 + m / 60 * 952;                   // 24-unit inset so the end dot is not clipped
  const Y = g => 18 + (230 - g) / 190 * 196;          // 40–230 mg/dL
  const YE = e => 240 - (e - 60) / 260 * 110;          // terrain in the lower band
  const pct = (v, total) => (v / total * 100) + "%";
  const level = g => (g < 70 || g > 250) ? "critical" : g > 180 ? "high" : "range";
  const css = name => getComputedStyle(document.documentElement).getPropertyValue(name).trim();
  const paper = {{ range: css("--ink"), high: css("--high-ink"), critical: css("--low-ink") }};
  const face = {{ range: "#FFFFFF", high: "#FF5500", critical: "#FF0055" }};

  function drawPlot() {{
    let d = "", t = "M0 240", stops = "", last = null;
    for (let m = 0; m <= 60; m += 0.5) {{
      const g = spline(G, m), x = X(m);
      d += (m ? " L" : "M") + x.toFixed(1) + " " + Y(g).toFixed(1);
      t += " L" + x.toFixed(1) + " " + YE(spline(E, m)).toFixed(1);
      const l = level(g);
      if (l !== last) {{
        const at = (X(m) / 10).toFixed(2) + "%";
        if (last) stops += '<stop offset="' + at + '" stop-color="' + paper[last] + '"/>';
        stops += '<stop offset="' + at + '" stop-color="' + paper[l] + '"/>';
        last = l;
      }}
    }}
    $("p-glucose").setAttribute("d", d);
    $("p-terrain").setAttribute("d", t + " L1000 240 Z");
    $("g-range").innerHTML = stops;
    $("p-band").setAttribute("y", Y(180)); $("p-band").setAttribute("height", Y(70) - Y(180));
    $("p-carbs").setAttribute("x1", X(CARBS_AT)); $("p-carbs").setAttribute("x2", X(CARBS_AT));
    $("thr-high").style.top = pct(Y(180), 240); $("thr-low").style.top = pct(Y(70), 240);
    $("carbs-label").style.left = pct(X(CARBS_AT), 1000);
    $("p-gap").setAttribute("x", X(GAP[0])); $("p-gap").setAttribute("width", X(GAP[1]) - X(GAP[0]));
    $("gap-label").style.left = pct(X((GAP[0] + GAP[1]) / 2), 1000);
  }}

  const ARROWS = [[2, -45], [1, 0], [-1, 45], [-2, 90]];   // slope per minute → rotation of the ↗ glyph
  function arrowFor(m) {{
    const lo = Math.max(m - 2, 0), hi = Math.min(m + 2, 60);
    const slope = (spline(G, hi) - spline(G, lo)) / (hi - lo);
    for (const [min, rot] of ARROWS) if (slope >= min) return rot;
    return 135;
  }}
  // Reading age as on iPhone: CareLink delivers each reading 6–10 min old. From minute 42
  // no new reading arrives (no signal): the watch keeps the last value and its age grows,
  // turning yellow after 10 min and "--" after 15 min, exactly like the Glance.
  const GAP = [42, 59];
  const AGE = {{ ca: n => "actualitzat fa " + n + " min", es: n => "actualizado hace " + n + " min", en: n => "updated " + n + " min ago" }};
  const SAVED = {{ ca: "CH DESATS", es: "CH GUARDADOS", en: "CH SAVED" }};
  const inGap = m => m >= GAP[0] && m < GAP[1];
  // Words for assistive technology: the arrow and colours are visual only.
  const TREND = {{ ca: {{"-45": "pujant ràpid", "0": "pujant", "45": "estable", "90": "baixant", "135": "baixant ràpid"}},
                   es: {{"-45": "subiendo rápido", "0": "subiendo", "45": "estable", "90": "bajando", "135": "bajando rápido"}},
                   en: {{"-45": "rising fast", "0": "rising", "45": "steady", "90": "falling", "135": "falling fast"}} }};
  const SAY = {{
    ca: {{ minute: m => "minut " + m, none: n => "sense lectura recent, l'última és de fa " + n + " min", label: "Minut de la sortida d'exemple",
          watch: "Rellotge d'exemple", group: "Idioma", saved: "CH desats" }},
    es: {{ minute: m => "minuto " + m, none: n => "sin lectura reciente, la última es de hace " + n + " min", label: "Minuto de la salida de ejemplo",
          watch: "Reloj de ejemplo", group: "Idioma", saved: "HC guardados" }},
    en: {{ minute: m => "minute " + m, none: n => "no recent reading, the last one is " + n + " min old", label: "Minute of the example ride",
          watch: "Example watch", group: "Language", saved: "carbs saved" }} }};
  const ageAt = m => inGap(m) ? 6 + Math.floor(m - GAP[0]) : 6 + (Math.floor(m) % 5);   // 6–10 min, as CareLink on iPhone
  let minute = 0;

  function paint() {{
    const age = ageAt(minute);
    const shown = Math.max(0, minute - age);                // the reading on the watch was measured `age` min ago
    const g = Math.round(spline(G, shown)), l = level(g);
    const stale = age > 15;
    const watch = $("watch");
    watch.style.setProperty("--v", stale ? "#FFFFFF" : face[l]);
    watch.style.setProperty("--a", age > 10 ? "#E8C547" : "#FFFFFF");
    $("w-value").textContent = stale ? "--" : g;
    $("w-arrow").style.visibility = stale ? "hidden" : "visible";
    $("w-arrow").style.transform = "rotate(" + arrowFor(shown) + "deg)";
    const saved = minute >= CARBS_AT && minute < CARBS_AT + 4;
    $("w-age").innerHTML = AGE[lang](age) + (saved ? '<span class="saved">' + SAVED[lang] + '</span>' : "");
    $("s-clock").textContent = Math.round(minute) + " min";
    const left = pct(X(minute), 1000);
    $("s-cursor").style.left = left;
    $("s-dot").style.left = left;
    $("s-dot").style.top = pct(Y(spline(G, minute)), 240);
    $("s-dot").style.setProperty("--dotc", paper[level(spline(G, minute))]);   // the real glucose now
    const read = $("s-read");                                   // when the watch's reading was measured
    read.hidden = stale;
    read.style.left = pct(X(shown), 1000);
    read.style.top = pct(Y(spline(G, shown)), 240);
    $("scrub").value = Math.round(minute);
    const glyph = {{"-45": "↑", "0": "↗", "45": "→", "90": "↘", "135": "↓"}}[String(arrowFor(shown))];
    $("s-mini").innerHTML = '<b style="color:' + (stale ? "var(--ink)" : paper[l]) + '">' + (stale ? "--" : g + " " + glyph) + '</b> '
      + '<span style="color:' + (age > 10 ? "#7D5700" : "var(--muted)") + '">' + AGE[lang](age) + '</span>';
    // Spoken form of the same state, without a live region so autoplay never floods a screen reader.
    const say = SAY[lang];
    const reading = stale ? say.none(age) : g + " mg/dL, " + TREND[lang][String(arrowFor(shown))] + ", " + AGE[lang](age);
    const spoken = say.minute(Math.round(minute)) + ": " + reading + (saved ? ", " + say.saved : "");
    $("scrub").setAttribute("aria-valuetext", spoken);
    $("scrub").setAttribute("aria-label", say.label);
    watch.setAttribute("aria-label", say.watch + ", " + spoken);
  }}

  // One authored moment: the ride plays once through, then waits for the reader.
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  let playing = !still, started = null;
  // Normal minutes take 1 unit of time, minutes in the grey stretch 2.5: the stale part is seen.
  const SLOW = 2.5, UNITS = 60 + (GAP[1] - GAP[0]) * (SLOW - 1);
  const RIDE_MS = Math.round(21000 * UNITS / 60);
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
  const stop = () => {{ playing = false; $("replay").dataset.playing = "false"; }};
  $("replay").addEventListener("click", () => {{
    if (playing) return stop();
    $("replay").dataset.playing = "true"; started = null; playing = true; requestAnimationFrame(frame);
  }});
  const scrub = $("scrub");
  scrub.addEventListener("input", () => {{ stop(); minute = Number(scrub.value); paint(); }});
  ["pointerdown", "focus", "keydown"].forEach(e => scrub.addEventListener(e, stop));
  if (still) {{ minute = CARBS_AT; $("replay").dataset.playing = "false"; }}
  drawPlot();

  function setLang(next) {{
    lang = next;
    document.body.dataset.lang = lang;
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-set]").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.set === lang)));
    document.querySelector(".langs").setAttribute("aria-label", SAY[lang].group);
    try {{ localStorage.setItem("glycosport-lang", lang); }} catch (e) {{}}
    if (!location.hash || codes.some(c => location.hash === "#" + c)) {{
      try {{ history.replaceState(null, "", "#" + lang); }} catch (e) {{}}
    }}
    paint();
  }}
  document.querySelectorAll("[data-set]").forEach(b => b.addEventListener("click", () => setLang(b.dataset.set)));
  addEventListener("hashchange", () => {{ const code = codes.find(c => location.hash === "#" + c); if (code) setLang(code); }});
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
      const link = button.previousElementSibling;
      const range = document.createRange();
      range.selectNodeContents(link);
      const sel = getSelection(); sel.removeAllRanges(); sel.addRange(range);
      show(KEYS[lang]);
    }};
    try {{ navigator.clipboard.writeText(button.dataset.copy).then(done, select); }} catch (e) {{ select(); }}
  }}));
  setLang(lang);
  // If the hero video can't load, remove it so the placeholder underneath shows.
  const video = document.querySelector(".video-hero video");
  if (video) {{ const drop = () => video.remove(); video.addEventListener("error", drop, true); if (video.error) drop(); }}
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

# The sport variant is kept for reference; the minimal one is the published guide (docs/guia.html).
out = ROOT / "docs/guia-esport.html"
out.write_text(HTML)
print(out, len(HTML))

# Minimal variant: same content and brand (IBM Plex, clay, ink), quieter composition.
# Overrides are appended after the base CSS so they win at equal specificity.
MINIMAL_CSS = """
/* Minimal variant: whitespace first, flat 1px structure, a bento grid for the features. */
:root { --paper: #F7F8F6; --line: #E4E8E3; --muted: #5E6862; }
body::before { content: ""; position: fixed; inset: 0; pointer-events: none; z-index: -1;
  background: radial-gradient(60rem 40rem at 85% -10%, rgba(169, 96, 60, .06), transparent 70%); }
.wrap { max-width: 62rem; }
.bar { padding-block: 28px; }
.langs { border-radius: 8px; }
.langs button { border-radius: 6px; }
.hero { padding-block: 64px 112px; gap: 56px 64px; }
.hero h1 { font-style: normal; font-weight: 600; letter-spacing: -.03em; line-height: 1.04; font-size: clamp(2.5rem, 5.4vw, 4.2rem); }
.hero p { font-size: 18px; }
.status { font-size: 12px; letter-spacing: .05em; text-transform: uppercase; font-weight: 500; }
.watch { box-shadow: 0 0 0 1px var(--line), 0 0 0 12px #EEF1ED, 0 0 0 13px var(--line), 0 8px 24px rgba(23, 33, 28, .06); }
.session { margin-top: 24px; }
.session-head .clock { font-style: normal; font-weight: 600; }
.plot { border-radius: 12px; }
.plot svg { clip-path: inset(0 round 11px); }
.cursor { opacity: .3; width: 1px; }
.dot { box-shadow: 0 0 0 3px var(--surface); }
section { padding-block: 112px; }
h2 { font-weight: 600; letter-spacing: -.02em; }
.lead { margin-bottom: 48px; }
.chain li::before { width: 11px; height: 11px; top: 7px; border: 1.5px solid var(--ink); background: var(--paper); }
.chain li:not(:last-child)::after { top: 12px; left: 11px; height: 1.5px; background: #B9C2BC; }
.chain li.slow:not(:last-child)::after { background: repeating-linear-gradient(90deg, #B9C2BC 0 6px, transparent 6px 11px); }
.chain li.app::before { width: 15px; height: 15px; top: 5px; left: -2px; background: var(--clay); border-color: var(--clay); box-shadow: none; }
.chain li:last-child::before { background: var(--ink); }
.features { grid-template-columns: repeat(6, minmax(0, 1fr)); gap: 16px; }
.feature { grid-column: span 3; background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 32px;
  transition: box-shadow .2s ease; }
.feature:hover { box-shadow: 0 2px 8px rgba(23, 33, 28, .04); }
.feature:nth-child(1), .feature:nth-child(4) { grid-column: span 4; }
.feature:nth-child(2), .feature:nth-child(3) { grid-column: span 2; }
.feature h3 { margin-bottom: 12px; }
.watches { border-radius: 12px; padding: 32px; }
.steps > li::before { border: 1px solid var(--line); border-radius: 6px; background: var(--surface); color: var(--ink);
  font: 600 14px/1.8rem var(--font-body); height: 1.9rem; width: 1.9rem; }
.guide-grid { gap: 56px 64px; }
.warn { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 28px 32px; }
.disclaimer { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 28px 32px; }
.zone-row { border-radius: 8px; }
footer { padding-block: 40px 64px; }
.rv { opacity: 0; transform: translateY(8px); }
.rv.in { opacity: 1; transform: none; transition: opacity .4s cubic-bezier(.16, 1, .3, 1), transform .4s cubic-bezier(.16, 1, .3, 1);
  transition-delay: calc(var(--i, 0) * 80ms); }
@media (max-width: 760px) {
  .features { grid-template-columns: minmax(0, 1fr); }
  .feature, .feature:nth-child(n) { grid-column: auto; padding: 24px; }
  section { padding-block: 72px; }
  .hero { padding-block: 24px 64px; }
  .chain li:not(:last-child)::after { top: 18px; left: 5px; width: 1.5px; height: auto; }
  .chain li.slow:not(:last-child)::after { background: repeating-linear-gradient(180deg, #B9C2BC 0 6px, transparent 6px 11px); }
}
@media (prefers-reduced-motion: reduce) { .rv { opacity: 1; transform: none; } }
"""

# Gentle entrance for blocks that start below the fold; anything already on screen stays put.
MINIMAL_JS = """<script>
(() => {
  if (!("IntersectionObserver" in window) || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const io = new IntersectionObserver(entries => entries.forEach(e => {
    if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); }
  }), { threshold: 0, rootMargin: "0px 0px -4% 0px" });
  document.querySelectorAll("section > h2, section > .lead, .feature, .path, .compat, .steps, .warn, .guide-grid > details, .disclaimer")
    .forEach((el, i, all) => {
      if (el.getBoundingClientRect().top < innerHeight) return;
      if (el.classList.contains("feature")) el.style.setProperty("--i", [...el.parentNode.children].indexOf(el));
      el.classList.add("rv");
      io.observe(el);
    });
})();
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
  // Jumping to a section or printing must not land on blocks still waiting to fade in.
  const showAll = () => document.querySelectorAll(".rv").forEach(el => el.classList.add("in"));
  document.addEventListener("click", e => { if (e.target.closest('a[href^="#"]')) showAll(); });
  addEventListener("hashchange", showAll);
  addEventListener("beforeprint", showAll);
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
      dev.querySelectorAll('[role="tab"]').forEach(b => b.setAttribute("aria-selected", String(b.dataset.go === tabOf[view])));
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
        const twin = document.querySelector('#os-pick [data-os="' + (p.dataset.platform === "ios" ? "ios" : "android") + '"]');
        if (twin) twin.click();
        return;
      }
      const b = e.target.closest("[data-go]");
      if (b) go(b.closest(".device"), b.dataset.go);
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

minimal = HTML.replace("</style>", MINIMAL_CSS + "</style>", 1) + MINIMAL_JS + PAGE_JS

# --- Presentation page: full-width video hero, centred title, 1200 px content ----------
# Put the video file next to docs/guia.html and set its name here; until then a
# placeholder keeps the space.
VIDEO = None          # e.g. "glycosport.mp4"
POSTER = None         # optional still image shown before the video plays

placeholder = ('<div class="video-placeholder"><span class="logo big" role="img" aria-label="Glycosport"></span>'
               + t("Vídeo de presentació", "Vídeo de presentación", "Presentation video", "span", "video-note") + '</div>')
if VIDEO:
    video_block = placeholder + (f'<video src="{VIDEO}"' + (f' poster="{POSTER}"' if POSTER else "") +
                   ' autoplay muted loop playsinline aria-label="Glycosport"></video>')
else:
    video_block = placeholder

PRESENT_HERO = f"""    <div class="video-hero">{video_block}</div>
    <div class="title-block">
      {HERO_H1}
    </div>
    <div class="present">
      <div class="intro">
        {HERO_INTRO}
        {HERO_SUB}
        {HERO_TRUST}
        {HERO_JOIN}
      </div>
      <div class="demo">
        {HERO_WATCH}
        {HERO_SESSION}
      </div>
    </div>

"""

PRESENT_CSS = """
/* Presentation page: video band edge to edge, centred title, content box up to 1200 px. */
body { overflow-x: clip; }
.wrap { max-width: 75rem; }
.video-hero { width: 100vw; margin-inline: calc(50% - 50vw); aspect-ratio: 16 / 9; max-height: 55vh;
  background: #E9EDE8; position: relative; overflow: hidden; }
.video-hero video { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; display: block; }
.video-placeholder { position: absolute; inset: 0; display: grid; place-content: center; justify-items: center; gap: 16px; }
.logo.big { width: clamp(120px, 16vw, 220px); opacity: .5; }
@media (max-width: 760px) { .logo.big { display: none; } }
.video-note { font-size: 14px; color: var(--muted); }
.title-block { text-align: center; padding-block: 64px 28px; }
.title-block h1 { font-family: var(--font-display); font-weight: 600; letter-spacing: -.03em; line-height: 1.04;
  font-size: clamp(2.6rem, 6vw, 5rem); margin: 0; text-wrap: balance; }
.present { display: grid; gap: 56px; padding-block: 0 112px; }
.intro { display: grid; gap: 16px; justify-items: center; text-align: center; }
.intro > p { margin: 0; color: var(--muted); font-size: 20px; max-width: 38rem; }
.intro > .trust { max-width: 38rem; color: var(--ink); }
.intro > p:nth-of-type(-n+3) { color: var(--ink); }   /* the first paragraph, in its three languages */
.intro .join { justify-items: center; margin-top: 8px; }
.intro .download { justify-items: center; }
.intro .stores, .intro .jump { justify-content: center; }
.intro .trust { flex-direction: row; align-items: flex-start; text-align: left; }   /* shield sits with its text */
.demo { display: grid; grid-template-columns: minmax(0, 340px) minmax(0, 1fr); gap: 48px; align-items: center; }
.demo .session { grid-column: auto; margin: 0; }
/* Layout pass: one rhythm (tight head, generous section break), no empty half in the guide,
   a real tablet tier, and a closing note instead of a lone disclaimer section. */
section { padding-block: 72px; }
h2 { margin-bottom: 12px; }
.lead, .trouble-lead { margin-bottom: 40px; }
#compatibilitat h2 { margin-bottom: 40px; }
section#avis { border-top: 0; padding-block: 0 72px; }
.trouble-row { grid-template-columns: minmax(0, 22rem) minmax(0, 1fr); }
.trouble dd { max-width: 40rem; }
.need { position: sticky; top: 24px; }
.families { grid-template-columns: repeat(auto-fill, minmax(11rem, 1fr)); }
@media (min-width: 1120px) {
  #guia { display: grid; grid-template-columns: minmax(0, 36rem) minmax(0, 1fr); column-gap: 56px; }
  #guia > * { grid-column: 1 / -1; }
  #guia > .steps { grid-column: 1; margin-bottom: 56px; }
  #guia > .warn { grid-column: 2; align-self: start; margin: 0; }
  .guide-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}
@media (max-width: 1023px) {
  .features { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .feature:nth-child(n) { grid-column: auto; }
  .compat { grid-template-columns: minmax(0, 1fr); }
  .need { position: static; }
}
@media (max-width: 760px) {
  section { padding-block: 48px; }
  .bar { padding-block: 16px; }
  .trouble-row { grid-template-columns: minmax(0, 1fr); }
}
@media (max-width: 560px) {
  .features { grid-template-columns: minmax(0, 1fr); }
  .intro > p { text-align: left; }
  .intro .trust { flex-direction: row; text-align: left; align-items: flex-start; }
  .warn { grid-template-columns: minmax(0, 1fr); }
  .warn svg { grid-row: auto; }
}
@media (max-width: 860px) {
  .mini { display: inline; margin-right: auto; order: 1; }
  .session-head .clock { order: 2; font-size: 1.1rem; }
  .replay { order: 3; }
  .session-head { flex-wrap: wrap; row-gap: 8px; align-items: center; }
  .session-head .title { flex-basis: 100%; }
  .demo { grid-template-columns: minmax(0, 1fr); gap: 32px; }
  .title-block { padding-block: 40px 20px; }
  .present { gap: 40px; padding-block: 0 72px; }
  .intro > p { font-size: 18px; }
}
"""

# Type system: 12 / 14 / 17 / 20 / 22 / 40 / 76 px (plus the watch's own sizes), in rem so the
# reader's browser text size is respected. Appended last; later rules win.
TYPE_CSS = """
:root { --font-display: "IBM Plex Sans Condensed", "IBM Plex Sans", "Roboto Condensed", "Arial Narrow", system-ui, sans-serif; }
body { font-size: 1.0625rem; }
.intro > p, .lead { line-height: 1.5; }
.intro > p { font-size: 1.25rem; }
.lead { font-size: 1.25rem; max-width: 36rem; }
.trouble dd, .trouble-foot { max-width: 36rem; }
h3 { font-size: 1.375rem; }
.session-head .title, .trust strong { font-size: 1.0625rem; }
strong { font-weight: 700; }
.need span.sub, .watches > p, .models summary > span:last-child, .family ul, .watches .planned, footer,
.chain li small, .replay, .copy, .hint, .zone-caption, .video-note, .legend, .session-foot, .langs button, .jump { font-size: 0.875rem; }
.chip, .legend .chip, .plot .mark-label, .plot .tick, .plot .thr, .plot .gap-label, .store small { font-size: 0.75rem; }
.family h4 { font-size: 0.875rem; letter-spacing: .02em; }
.glance .age { font-weight: 600; }
@media (max-width: 560px) { .intro > p, .lead { font-size: 1.125rem; } }

/* Critique pass: platform picker, folded reference, wider desktop use, status-like store items, closing line. */
.os-pick { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: -16px 0 40px; }
.os-pick > span { color: var(--muted); font-size: .875rem; margin-right: 4px; }
.os-pick button { font: 600 .875rem var(--font-body); min-height: 44px; padding: 0 16px; border: 1px solid var(--line); border-radius: 8px;
  background: var(--surface); color: var(--ink); cursor: pointer; }
.os-pick button:hover { border-color: #8A918C; }
.os-pick button[aria-pressed="true"] { background: var(--ink); border-color: var(--ink); color: var(--paper); }
.os-line { display: block; }
body[data-os="ios"] .os-android, body[data-os="android"] .os-ios { display: none !important; }
.guide-grid { display: block; max-width: 48rem; border-top: 1px solid var(--line); }
.more { border-bottom: 1px solid var(--line); }
.more summary { cursor: pointer; list-style: none; display: flex; align-items: center; gap: 12px; min-height: 56px; padding-block: 8px; }
.more summary::-webkit-details-marker { display: none; }
.more summary::before { content: "+"; width: 1.1em; color: var(--clay); font: 700 1.25rem/1 var(--font-body); flex: none; }
.more[open] summary::before { content: "−"; }
.more summary h3 { margin: 0; }
.more > :not(summary) { margin-left: calc(1.1em + 12px); }
.more[open] { padding-bottom: 24px; }
.need span.sub { font-size: 1rem; }
.store.soon { background: transparent; color: var(--muted); border: 1px dashed #8A918C; opacity: 1; }
.closing { text-align: center; font: 600 1.375rem/1.35 var(--font-display); max-width: 32rem; margin: 56px auto 0; text-wrap: balance; }
.closing a { color: var(--link); text-underline-offset: 4px; overflow-wrap: anywhere; }
.trouble-foot a { color: var(--link); text-underline-offset: 3px; overflow-wrap: anywhere; }
.legend i { box-shadow: 0 0 0 3px var(--face); }
body.watch-on .mini { visibility: hidden; }
@media (min-width: 1024px) {
  .paths { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 64px; }
  .feature:nth-child(n) { grid-column: span 3; }
}
.jump.stuck { position: fixed; top: 0; left: 0; right: 0; z-index: 10; justify-content: center; flex-wrap: nowrap; overflow-x: auto;
  padding-inline: 16px; background: var(--paper); border-bottom: 1px solid var(--line); box-shadow: 0 2px 8px rgba(23, 33, 28, .06); }
.jump.stuck a { white-space: nowrap; flex: none; }
#rellotges, #guia, #problemes { scroll-margin-top: 64px; }
html { scroll-padding-top: 72px; }   /* keyboard focus never lands under the pinned links */
.jump a[aria-current] { color: var(--link); text-decoration-color: currentColor; text-decoration-thickness: 2px; }
.jump { gap: 0 clamp(16px, 2.5vw, 32px); font: 600 clamp(0.875rem, 0.78rem + 0.45vw, 1.125rem)/1.2 var(--font-display);
  text-transform: uppercase; letter-spacing: .04em; }
.jump a { display: inline-block; padding-block: 12px; line-height: 20px; text-decoration-thickness: 1px; transition: transform .2s cubic-bezier(.16, 1, .3, 1), color .2s ease; }
.jump a:hover, .jump a:focus-visible { transform: scale(1.1); }
@media (prefers-reduced-motion: reduce) { .jump a { transition: color .2s ease; } .jump a:hover, .jump a:focus-visible { transform: none; } }
@media print { .jump.stuck { position: static; } }

/* apple.com pass: frosted pinned menu, the real app in a phone frame, gentle damped depth, a watch that breathes. */
@supports ((backdrop-filter: blur(1px)) or (-webkit-backdrop-filter: blur(1px))) {
  .jump.stuck { background: rgba(250, 250, 250, .72); -webkit-backdrop-filter: saturate(180%) blur(20px); backdrop-filter: saturate(180%) blur(20px);
    box-shadow: 0 1px 0 rgba(23, 33, 28, .06); }
}
@media (prefers-reduced-transparency: reduce) { .jump.stuck { background: var(--paper); -webkit-backdrop-filter: none; backdrop-filter: none; } }
.app-show { text-align: center; }
.app-show .lead { margin-inline: auto; }
.device { margin: 8px auto 0; width: min(320px, 82vw); padding: 10px; border-radius: 44px; background: #121614;
  box-shadow: 0 30px 60px -20px rgba(23, 33, 28, .35), 0 0 0 1px rgba(23, 33, 28, .12); }
.screen { position: relative; aspect-ratio: 1080 / 2400; border-radius: 34px; overflow: hidden; background: #0E1311;
  display: flex; flex-direction: column; text-align: left; }
.screen img { display: block; width: 100%; height: auto; }
.screen .sbar { flex: none; }
.scroller { flex: 1; min-height: 0; overflow-y: auto; scrollbar-width: none; }
.scroller::-webkit-scrollbar { display: none; }
.scroller:focus-visible { outline: 3px solid var(--clay); outline-offset: -3px; }
.view { position: relative; }
.hot { position: absolute; border: 0; padding: 0; background: transparent; cursor: pointer; border-radius: 12px; }
.hot:focus-visible { outline: 3px solid var(--clay); outline-offset: 0; }
.hot.open { left: 8%; width: 84%; top: 64.7%; height: 13%; }
.hot:hover { background: rgba(255, 255, 255, .06); }
.hot.open.hint { animation: tap-hint 1.6s ease-in-out 2; }
@keyframes tap-hint { 50% { background: rgba(255, 255, 255, .12); box-shadow: 0 0 0 2px rgba(255, 255, 255, .35) inset; } }
/* Back stays reachable while the workout scrolls: a real button pinned over the app's own arrow. */
.back { position: sticky; top: 8px; z-index: 2; display: grid; place-items: center; width: 44px; height: 44px; margin: 8px 0 -52px 10px;
  border: 0; border-radius: 50%; background: rgba(30, 36, 33, .88); color: #E58A5C; cursor: pointer; }
.back svg { width: 20px; height: 20px; }
.back:focus-visible { outline: 3px solid var(--clay); outline-offset: 2px; }
/* A soft fade at the bottom says there is more below; it goes once you reach the end. */
.scroller { overscroll-behavior: auto; -webkit-mask-image: linear-gradient(#000 calc(100% - 36px), transparent);
  mask-image: linear-gradient(#000 calc(100% - 36px), transparent); }
.scroller.at-end { -webkit-mask-image: none; mask-image: none; }
.tabs button { position: relative; }
.tabs button::after { content: ""; position: absolute; inset: -10px 0 0; }   /* ≥44 px tall even on narrow phones */
.tabs button:hover { background: rgba(255, 255, 255, .05); }
@media (max-width: 760px) { .device { width: min(320px, 82vw, 33svh); } }   /* leaves page above and below to scroll */
@media (prefers-reduced-motion: reduce) { .hot.open.hint { animation: none; } }
.device.ios { border-radius: 56px; padding: 11px; }
.device.ios .screen { aspect-ratio: 1206 / 2622; border-radius: 46px; }
.device.ios .hot.open { left: 4%; width: 92%; top: 58.6%; height: 13%; }
.app-show[data-platform="ios"] .device.android, .app-show[data-platform="android"] .device.ios { display: none; }
.app-pick { justify-content: center; margin: -16px 0 32px; }
.tabbar { position: relative; flex: none; }
.tabs { position: absolute; inset: 0 0 25% 0; display: grid; grid-template-columns: repeat(3, 1fr); }
.tabs button { border: 0; background: transparent; cursor: pointer; }
.tabs button:focus-visible { outline: 3px solid var(--clay); outline-offset: -3px; border-radius: 12px; }
.app-note { margin: 16px auto 0; font-size: .875rem; color: var(--muted); }
@keyframes breathe { 50% { transform: translateY(-5px); } }
@media (prefers-reduced-motion: no-preference) { #watch { animation: breathe 6s ease-in-out infinite; } }

/* Headings and menu in Alumni Sans: tall, narrow, sporty. Text and the watch keep IBM Plex. */
:root { --font-head: "Alumni Sans", "IBM Plex Sans Condensed", "Arial Narrow", sans-serif; }
h1, h2, h3, .title-block h1, .jump, .closing { font-family: var(--font-head); letter-spacing: 0; }
.title-block h1 { font-weight: 700; font-size: clamp(3.25rem, 8vw, 6rem); line-height: .95; }
h2 { font-weight: 700; font-size: clamp(2.25rem, 4.6vw, 3.25rem); line-height: 1; }
h3 { font-weight: 650; font-size: 1.75rem; line-height: 1.05; }
.jump { font-weight: 700; font-size: clamp(0.8rem, 5vw - 3px, 1.5rem); letter-spacing: .05em; flex-wrap: nowrap;
  column-gap: clamp(10px, 2.5vw, 32px); }   /* the type shrinks with the screen so the three links always fit one line */
.jump.stuck { padding-inline: 8px; }
.jump .short { display: none; }
@media (max-width: 640px) {   /* phones: shorter labels, so the type can stay larger */
  .jump .full { display: none; }
  .jump .short { display: inline; }
  .jump { font-size: clamp(0.8rem, 6.4vw - 4px, 1.5rem); }
}
.jump a { white-space: nowrap; }
.jump a { line-height: 20px; }
.closing { font-weight: 650; font-size: 2rem; line-height: 1.3; }

/* Feature cards: Phosphor icon on each; the Data Field card wears the watch face, the data card the soft accent. */
.ficon { width: 32px; height: 32px; color: var(--clay); margin-bottom: 16px; display: block; }
.feature:nth-child(1) { background: var(--face); border-color: var(--face); color: #F2F4F1; }
.feature:nth-child(1) p { color: #B9C2BC; }
.feature:nth-child(1) .ficon { color: #E58A5C; }
.feature:nth-child(4) { background: var(--clay-soft); border-color: var(--clay-soft); }
.feature:nth-child(4) p { color: #4A4038; }
.warn svg { width: 40px; height: 40px; }
@media print { .jump.stuck { position: static; } }
@media print { .rv { opacity: 1 !important; transform: none !important; } }

/* Privacy and cookie policies in dialogs; the links still go to the pages without JavaScript. */
dialog.policy { width: min(44rem, calc(100vw - 32px)); max-height: min(86vh, 900px); padding: 0; border: 0; border-radius: 16px;
  background: var(--surface); color: var(--ink); box-shadow: 0 30px 80px -20px rgba(23, 33, 28, .45); overflow: hidden; }
dialog.policy[open] { display: flex; flex-direction: column; }
dialog.policy::backdrop { background: rgba(14, 19, 17, .55); }
html:has(dialog.policy[open]) { overflow: hidden; }
.policy-head { display: flex; align-items: center; justify-content: space-between; gap: 16px; padding: 20px 20px 0 28px; }
.policy-head h2 { margin: 0; font-size: clamp(1.75rem, 4vw, 2.25rem); }
.policy-close { flex: none; display: grid; place-items: center; width: 44px; height: 44px; border: 0; border-radius: 50%;
  background: transparent; color: var(--ink); cursor: pointer; }
.policy-close:hover { background: rgba(23, 33, 28, .06); }
.policy-close svg { width: 20px; height: 20px; }
.policy-updated { margin: 4px 28px 0; font-size: .875rem; color: var(--muted); }
.policy-body { overflow-y: auto; padding: 16px 28px 28px; overscroll-behavior: contain; }
.policy-body > div { display: flex; flex-direction: column; gap: 14px; }
.policy-body h3 { font-size: 1.375rem; margin: 12px 0 0; }
.policy-body p, .policy-body ul { margin: 0; max-width: 38rem; }
.policy-body ul { padding-left: 1.2em; display: grid; gap: 6px; }
.policy-body .lead { font-size: 1.125rem; margin: 0; }
.policy-body .data { margin: 0; border: 1px solid var(--line); border-radius: 12px; overflow: hidden; }
.policy-body .row { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.2fr); gap: 4px 16px; padding: 12px 16px; border-top: 1px solid var(--line); }
.policy-body .row:first-child { border-top: 0; }
.policy-body .row dd { margin: 0; color: var(--muted); }
.policy-body .notice { border-left: 3px solid var(--clay); padding-left: 14px; }
.policy-body .contact { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }
.policy-body .email { font-weight: 600; }
.policy-body a { color: var(--link); }
@media (max-width: 560px) { .policy-body .row { grid-template-columns: minmax(0, 1fr); } .policy-head { padding-left: 20px; } .policy-body, .policy-updated { padding-inline: 20px; margin-inline: 0; } .policy-updated { padding-left: 20px; } }

/* Page ground #FAFAFA. */
:root { --paper: #FAFAFA; }
"""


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


start = minimal.index('    <div class="hero">\n')
end = minimal.index('    <section id="com-funciona">')
present = minimal[:start] + PRESENT_HERO + minimal[end:]
present = present.replace("</style>", PRESENT_CSS + TYPE_CSS + "</style>", 1)
# Only the weights this page uses (the sport variant keeps its italics).
present = re.sub(r'https://fonts\.googleapis\.com/css2\?[^"]+',
                 "https://fonts.googleapis.com/css2?family=Alumni+Sans:wght@500..800&family=IBM+Plex+Sans:wght@400;500;600;700&family=IBM+Plex+Sans+Condensed:wght@600;700&display=swap",
                 present, count=1)
present = typographic(present)
out = ROOT / "docs/guia.html"
out.write_text(present)
print(out, len(present))
