#!/usr/bin/env python3
"""Builds docs/guia.html: the public Glycosport guide in Catalan, Spanish and English.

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


HTML = f"""<title>Glycosport</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Sans:ital,wght@0,400;0,500;0,600;1,400&family=IBM+Plex+Sans+Condensed:wght@500;600;700&display=swap">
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
  --go: #2F8F4E;         /* app switch green */
  --face: #0E1311;       /* watch face, as in the app */
  --face-ink: #FFFFFF;
  --high: #FF5500;       /* the watch's own range colours */
  --critical: #FF0055;
  --carbs: #C2410C;
  --insulin: #6D28D9;
  --glucose: #2B8AC0;
  --font-body: "IBM Plex Sans", -apple-system, "Segoe UI", Roboto, sans-serif;
  --font-display: "IBM Plex Sans Condensed", "IBM Plex Sans", "Arial Narrow", sans-serif;
  color-scheme: light;
}}
* {{ box-sizing: border-box; }}
body {{ background: var(--paper); color: var(--ink); font-family: var(--font-body); font-size: 17px; line-height: 1.6; margin: 0; }}
body:not([data-lang]) .l:not(.l-ca), body[data-lang="ca"] .l:not(.l-ca), body[data-lang="es"] .l:not(.l-es), body[data-lang="en"] .l:not(.l-en) {{ display: none !important; }}
a {{ color: var(--clay); text-underline-offset: 3px; }}
:focus-visible {{ outline: 3px solid var(--clay); outline-offset: 3px; border-radius: 4px; }}
.wrap {{ max-width: 68rem; margin: 0 auto; padding-inline: 20px; }}

/* Top bar */
.bar {{ display: flex; align-items: center; justify-content: space-between; gap: 16px; padding-block: 18px; }}
.brand {{ display: flex; align-items: center; gap: 12px; font-family: var(--font-display); font-weight: 600; font-size: 22px; letter-spacing: .01em; }}
.logo {{ width: 84px; aspect-ratio: 1002 / 780; background: var(--ink);
  -webkit-mask: {LOGO} center / contain no-repeat; mask: {LOGO} center / contain no-repeat; }}
.langs {{ display: flex; gap: 4px; background: var(--surface); border: 1px solid var(--line); border-radius: 999px; padding: 3px; }}
.langs button {{ font: 500 14px var(--font-body); color: var(--muted); background: none; border: 0; border-radius: 999px; padding: 5px 12px; cursor: pointer; }}
.langs button[aria-pressed="true"] {{ background: var(--ink); color: var(--paper); }}

/* Hero */
.hero {{ display: grid; grid-template-columns: minmax(0, 1.15fr) minmax(0, .85fr); gap: 48px; align-items: center; padding-block: 40px 72px; }}
.hero h1 {{ font-family: var(--font-display); font-weight: 600; font-size: clamp(2.4rem, 5.6vw, 4rem); line-height: 1.02; letter-spacing: -.01em; margin: 0 0 20px; text-wrap: balance; }}
.hero p {{ font-size: 19px; color: var(--muted); max-width: 34rem; margin: 0 0 14px; }}
.status {{ display: inline-flex; gap: 8px; align-items: center; font-size: 14px; color: var(--ink); background: var(--clay-soft); border-radius: 999px; padding: 4px 14px 4px 10px; margin-top: 10px; }}
.status::before {{ content: ""; width: 8px; height: 8px; border-radius: 50%; background: var(--clay); }}

/* The watch: a round face with the real glance */
.watch-stage {{ display: flex; flex-direction: column; align-items: center; gap: 22px; }}
.watch {{ position: relative; width: min(100%, 330px); aspect-ratio: 1; border-radius: 50%; background: var(--face);
  box-shadow: 0 0 0 14px #2A302D, 0 0 0 16px #8A918C, 0 30px 60px -20px rgba(23, 33, 28, .45);
  display: grid; place-items: center; color: var(--face-ink); margin: 18px; }}
.glance {{ width: 74%; display: grid; grid-template-columns: 1fr auto; row-gap: 6px; align-items: center; }}
.glance .name {{ grid-column: 1 / -1; font: 600 15px var(--font-display); letter-spacing: .04em; color: #A7AFA6; }}
.glance .value {{ font: 700 clamp(64px, 19vw, 92px)/1 var(--font-display); letter-spacing: -.02em; color: var(--v, #fff); transition: color .25s; }}
.glance .arrow {{ width: 52px; height: 52px; color: var(--v, #fff); transition: color .25s, transform .3s; }}
.glance .age {{ grid-column: 1 / -1; font: 500 17px var(--font-display); color: var(--a, #fff); min-height: 2.6em; }}
.states {{ display: flex; flex-wrap: wrap; justify-content: center; gap: 8px; }}
.states button {{ font: 500 14px var(--font-body); color: var(--ink); background: var(--surface); border: 1px solid var(--line); border-radius: 999px; padding: 6px 14px; cursor: pointer; display: inline-flex; gap: 8px; align-items: center; }}
.states button i {{ width: 10px; height: 10px; border-radius: 50%; background: var(--dot); box-shadow: inset 0 0 0 1px rgba(0,0,0,.25); }}
.states button[aria-pressed="true"] {{ border-color: var(--ink); box-shadow: inset 0 0 0 1px var(--ink); }}
.states-note {{ font-size: 14px; color: var(--muted); text-align: center; max-width: 22rem; margin: 0; }}

/* Sections */
section {{ padding-block: 64px; border-top: 1px solid var(--line); }}
h2 {{ font-family: var(--font-display); font-weight: 600; font-size: clamp(1.8rem, 3.6vw, 2.5rem); line-height: 1.1; margin: 0 0 14px; text-wrap: balance; }}
h3 {{ font-family: var(--font-display); font-weight: 600; font-size: 1.35rem; line-height: 1.2; margin: 0 0 8px; }}
.lead {{ color: var(--muted); max-width: 40rem; margin: 0 0 36px; font-size: 18px; }}
.prose {{ max-width: 40rem; }}
.prose p {{ margin: 0 0 12px; }}

/* Data path */
.paths {{ display: grid; gap: 28px; }}
.path h3 {{ margin-bottom: 14px; }}
.chain {{ list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: 0; align-items: stretch; }}
.chain li {{ position: relative; background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 10px 16px; margin-right: 34px; margin-bottom: 10px; font-weight: 500; }}
.chain li small {{ display: block; font-weight: 400; color: var(--muted); font-size: 13px; }}
.chain li:not(:last-child)::after {{ content: ""; position: absolute; right: -28px; top: 50%; width: 22px; height: 2px; background: var(--clay); }}
.chain li:not(:last-child)::before {{ content: ""; position: absolute; right: -29px; top: calc(50% - 4px); border: 5px solid transparent; border-left: 6px solid var(--clay); border-right: 0; }}
.chain li.app {{ background: var(--ink); color: var(--paper); border-color: var(--ink); }}
.chain li.app small {{ color: #B9C2BC; }}
.path p {{ color: var(--muted); max-width: 44rem; margin: 6px 0 0; }}

/* Features */
.features {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(17rem, 1fr)); gap: 30px 40px; }}
.feature {{ min-width: 0; }}
.feature p {{ margin: 0; color: var(--muted); }}

/* Compatibility */
.compat {{ display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.4fr); gap: 40px; }}
.need {{ list-style: none; padding: 0; margin: 0; display: grid; gap: 14px; }}
.need li {{ padding-left: 26px; position: relative; }}
.need li::before {{ content: ""; position: absolute; left: 2px; top: .55em; width: 12px; height: 7px; border-left: 2px solid var(--go); border-bottom: 2px solid var(--go); transform: rotate(-45deg); }}
.need strong {{ display: block; }}
.need span.sub {{ color: var(--muted); font-size: 15px; }}
.watches {{ background: var(--surface); border: 1px solid var(--line); border-radius: 16px; padding: 22px 24px; }}
.watches > h3 {{ margin-bottom: 4px; }}
.watches > p {{ color: var(--muted); margin: 0 0 16px; font-size: 15px; }}
.families {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(13rem, 1fr)); gap: 16px 24px; }}
.family h4 {{ margin: 0 0 4px; font: 600 15px var(--font-body); color: var(--clay); }}
.family ul {{ list-style: none; margin: 0; padding: 0; font-size: 15px; }}

/* Guide */
.steps {{ list-style: none; counter-reset: step; padding: 0; margin: 0 0 48px; display: grid; gap: 18px; max-width: 44rem; }}
.steps > li {{ counter-increment: step; display: grid; grid-template-columns: 2.2rem minmax(0, 1fr); gap: 14px; }}
.steps > li::before {{ content: counter(step); font: 600 1.3rem/1.6rem var(--font-display); color: var(--clay); border-bottom: 2px solid var(--clay); height: 1.8rem; text-align: center; }}
.steps strong {{ display: block; }}
.guide-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(19rem, 1fr)); gap: 44px 48px; }}
.guide-grid > div {{ min-width: 0; }}
.guide-grid ul {{ padding-left: 1.1em; margin: 8px 0 0; }}
.guide-grid li {{ margin-bottom: 6px; }}
.warn {{ background: var(--surface); border: 1px solid var(--line); border-left: 4px solid var(--clay); border-radius: 4px 12px 12px 4px; padding: 18px 22px; max-width: 44rem; margin: 0 0 48px; }}
.warn h3 {{ margin-bottom: 6px; }}
.warn p {{ margin: 0 0 8px; }}

/* Data field tap zones */
.zones {{ display: grid; gap: 10px; margin: 14px 0 12px; max-width: 24rem; }}
.zone-row {{ display: grid; gap: 4px; background: var(--face); border-radius: 12px; padding: 4px; color: #fff; font: 600 15px var(--font-display); }}
.zone-row.two {{ grid-template-columns: 1fr 1fr; }}
.zone-row.three {{ grid-template-columns: 1fr 1fr 1fr; }}
.zone-row div {{ border: 1px dashed rgba(255, 255, 255, .35); border-radius: 8px; padding: 12px 6px; text-align: center; }}
.zone-row .c {{ color: #FF8A5C; }}
.zone-row .i {{ color: #C3A6FF; }}
.zone-caption {{ font-size: 14px; color: var(--muted); }}

.disclaimer {{ background: var(--clay-soft); border-radius: 16px; padding: 22px 26px; max-width: 48rem; }}
.disclaimer p {{ margin: 0; }}
footer {{ border-top: 1px solid var(--line); padding-block: 32px 48px; color: var(--muted); font-size: 15px; display: flex; flex-wrap: wrap; gap: 8px 28px; justify-content: space-between; }}
.mail {{ user-select: all; color: var(--ink); font-weight: 500; }}

@media (max-width: 760px) {{
  .hero {{ grid-template-columns: minmax(0, 1fr); padding-block: 16px 48px; gap: 28px; }}
  .compat {{ grid-template-columns: minmax(0, 1fr); }}
  section {{ padding-block: 48px; }}
  .watch {{ width: min(82vw, 300px); }}
}}
@media (prefers-reduced-motion: reduce) {{ * {{ transition: none !important; }} }}
</style>

<div class="wrap">
  <header class="bar">
    <div class="brand"><span class="logo" role="img" aria-label="Glycosport"></span></div>
    <div class="langs" role="group" aria-label="Idioma · Idioma · Language">
      <button type="button" data-set="ca" aria-pressed="true">CA</button>
      <button type="button" data-set="es" aria-pressed="false">ES</button>
      <button type="button" data-set="en" aria-pressed="false">EN</button>
    </div>
  </header>

  <main>
    <div class="hero">
      <div>
        <h1>{t("La glucosa de la bomba, al canell mentre fas esport.",
               "La glucosa de la bomba, en la muñeca mientras haces deporte.",
               "Your pump's glucose on your wrist while you train.")}</h1>
        {t("Glycosport porta la lectura de la MiniMed 780G al rellotge Garmin i la desa al costat de l'activitat, perquè vegis com respon la glucosa a cada entrenament.",
           "Glycosport lleva la lectura de la MiniMed 780G al reloj Garmin y la guarda junto a la actividad, para que veas cómo responde la glucosa a cada entrenamiento.",
           "Glycosport brings the MiniMed 780G reading to your Garmin watch and stores it next to your activity, so you can see how glucose responds to each workout.", "p")}
        {t("Per a iPhone i Android, amb un Glance i un Data Field per al rellotge.",
           "Para iPhone y Android, con un Glance y un Data Field para el reloj.",
           "For iPhone and Android, with a Glance and a Data Field for the watch.", "p")}
        {t("En proves privades", "En pruebas privadas", "In private testing", "span", "status")}
      </div>
      <div class="watch-stage">
        <div class="watch" id="watch" aria-live="polite">
          <div class="glance">
            <div class="name">GLYCOSPORT</div>
            <div class="value" id="w-value">128</div>
            <svg class="arrow" id="w-arrow" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 18 L18 6 M9 6 H18 V15" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>
            <div class="age" id="w-age"></div>
          </div>
        </div>
        <div class="states" role="group" aria-label="Glance">
          <button type="button" data-state="range" aria-pressed="true"><i style="--dot:#FFFFFF"></i>{t("En rang", "En rango", "In range")}</button>
          <button type="button" data-state="high" aria-pressed="false"><i style="--dot:#FF5500"></i>{t("Alta", "Alta", "High")}</button>
          <button type="button" data-state="low" aria-pressed="false"><i style="--dot:#FF0055"></i>{t("Baixa o &gt;250", "Baja o &gt;250", "Low or &gt;250")}</button>
          <button type="button" data-state="silent" aria-pressed="false"><i style="--dot:#E8C547"></i>{t("Sense resposta", "Sin respuesta", "No answer")}</button>
        </div>
        {t("Toca un estat per veure com el mostra el Glance.", "Toca un estado para ver cómo lo muestra el Glance.", "Tap a state to see how the Glance shows it.", "p", "states-note")}
      </div>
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
            <li>{t("Bomba", "Bomba", "Pump")}<small>MiniMed 780G</small></li>
            <li>MiniMed Mobile<small>{t("cada 5 min", "cada 5 min", "every 5 min")}</small></li>
            <li>CareLink<small>Medtronic</small></li>
            <li class="app">Glycosport<small>iPhone</small></li>
            <li>Garmin Connect</li>
            <li>{t("Rellotge", "Reloj", "Watch")}</li>
          </ol>
          {t("CareLink rep cada lectura uns 6 minuts després que la bomba la mesuri. Per això és normal que el rellotge mostri una lectura de 5 a 11 minuts i que MiniMed Mobile vagi un valor per davant.",
             "CareLink recibe cada lectura unos 6 minutos después de que la bomba la mida. Por eso es normal que el reloj muestre una lectura de 5 a 11 minutos y que MiniMed Mobile vaya un valor por delante.",
             "CareLink receives each reading about 6 minutes after the pump takes it, so a 5 to 11 minute old reading on the watch is normal, and MiniMed Mobile will be one value ahead.", "p")}
        </div>
        <div class="path">
          <h3>Android</h3>
          <ol class="chain">
            <li>{t("Bomba", "Bomba", "Pump")}<small>MiniMed 780G</small></li>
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
      {t("Pensat per mirar-ho d'un cop d'ull durant l'esforç i analitzar-ho amb calma després.",
         "Pensado para mirarlo de un vistazo durante el esfuerzo y analizarlo con calma después.",
         "Built to be read at a glance during effort and studied calmly afterwards.", "p", "lead")}
      <div class="features">
        <div class="feature"><h3>Glance</h3>{t(
          "Consulta ràpida des de l'esfera, sense començar cap activitat. Cada cop que l'obres demana la lectura al telèfon. Toca'l per veure glucosa, mètriques, bomba i sensor.",
          "Consulta rápida desde la esfera, sin empezar ninguna actividad. Cada vez que lo abres pide la lectura al teléfono. Tócalo para ver glucosa, métricas, bomba y sensor.",
          "A quick look from the watch face, no activity needed. Each time you open it, it asks the phone for the reading. Tap it for glucose, metrics, pump and sensor.", "p")}</div>
        <div class="feature"><h3>Data Field</h3>{t(
          "La glucosa, la tendència i l'antiguitat dins la pantalla de l'activitat, renovades cada 2 minuts, amb l'objectiu temporal si està actiu.",
          "La glucosa, la tendencia y la antigüedad dentro de la pantalla de la actividad, renovadas cada 2 minutos, con el objetivo temporal si está activo.",
          "Glucose, trend and age inside your activity screen, refreshed every 2 minutes, plus the temporary target when it is on.", "p")}</div>
        <div class="feature"><h3>{t("CH i insulina des del rellotge", "HC e insulina desde el reloj", "Carbs and insulin from the watch")}</h3>{t(
          "Anota hidrats i insulina amb tres tocs sense aturar l'activitat. Si el telèfon no és a prop, el rellotge ho guarda i ho envia després.",
          "Anota hidratos e insulina con tres toques sin parar la actividad. Si el teléfono no está cerca, el reloj lo guarda y lo envía después.",
          "Log carbs and insulin in three taps without stopping. If the phone is out of reach, the watch keeps the entry and sends it later.", "p")}</div>
        <div class="feature"><h3>{t("Sessions", "Sesiones", "Sessions")}</h3>{t(
          "Cada activitat queda desada amb freqüència cardíaca, ritme, desnivell i glucosa, la resposta fins a una hora després i les anotacions. Pots comparar fins a 3 sessions.",
          "Cada actividad queda guardada con frecuencia cardiaca, ritmo, desnivel y glucosa, la respuesta hasta una hora después y las anotaciones. Puedes comparar hasta 3 sesiones.",
          "Every activity is stored with heart rate, pace, elevation and glucose, the response up to an hour later, and your entries. Compare up to 3 sessions.", "p")}</div>
        <div class="feature"><h3>{t("Colors de rang", "Colores de rango", "Range colours")}</h3>{t(
          "Blanc dins la franja, taronja per sobre fins a 250 mg/dL, vermell gerd per sota o per sobre de 250. Igual al telèfon i al rellotge. Una lectura de més de 15 minuts mai es mostra com a actual.",
          "Blanco dentro del rango, naranja por encima hasta 250 mg/dL, rojo frambuesa por debajo o por encima de 250. Igual en el teléfono y en el reloj. Una lectura de más de 15 minutos nunca se muestra como actual.",
          "White in range, orange above it up to 250 mg/dL, raspberry below range or above 250. The same on phone and watch. A reading older than 15 minutes is never shown as current.", "p")}</div>
        <div class="feature"><h3>{t("Les teves dades, al teu telèfon", "Tus datos, en tu teléfono", "Your data stays on your phone")}</h3>{t(
          "Glycosport no té servidor propi. Pots exportar les sessions en JSON o CSV, importar-les en un altre telèfon, afegir l'HRV d'un fitxer FIT i, a l'iPhone, desar-ho a Apple Salut.",
          "Glycosport no tiene servidor propio. Puedes exportar las sesiones en JSON o CSV, importarlas en otro teléfono, añadir la HRV de un archivo FIT y, en el iPhone, guardarlo en Apple Salud.",
          "Glycosport has no server of its own. Export sessions as JSON or CSV, import them on another phone, add HRV from a FIT file and, on iPhone, save to Apple Health.", "p")}</div>
      </div>
    </section>

    <section id="compatibilitat">
      <h2>{t("Què necessites", "Qué necesitas", "What you need")}</h2>
      {t("Català, castellà i anglès. Glucosa en mg/dL o mmol/L.",
         "Catalán, castellano e inglés. Glucosa en mg/dL o mmol/L.",
         "Catalan, Spanish and English. Glucose in mg/dL or mmol/L.", "p", "lead")}
      <div class="compat">
        <ul class="need">
          <li><strong>{t("Bomba MiniMed 780G", "Bomba MiniMed 780G", "MiniMed 780G pump")}</strong><span class="sub">{t("amb l'app MiniMed Mobile", "con la app MiniMed Mobile", "with the MiniMed Mobile app")}</span></li>
          <li><strong>{t("iPhone amb iOS 18.2 o posterior", "iPhone con iOS 18.2 o posterior", "iPhone with iOS 18.2 or later")}</strong><span class="sub">{t("i un compte de CareLink on MiniMed Mobile pugi les dades", "y una cuenta de CareLink donde MiniMed Mobile suba los datos", "and a CareLink account that MiniMed Mobile uploads to")}</span></li>
          <li><strong>{t("o Android 8.0 o posterior", "o Android 8.0 o posterior", "or Android 8.0 or later")}</strong><span class="sub">{t("amb MiniMed Mobile al mateix telèfon", "con MiniMed Mobile en el mismo teléfono", "with MiniMed Mobile on the same phone")}</span></li>
          <li><strong>Garmin Connect</strong><span class="sub">{t("al telèfon, amb el rellotge aparellat", "en el teléfono, con el reloj emparejado", "on the phone, with your watch paired")}</span></li>
        </ul>
        <div class="watches">
          <h3>{t("Rellotges Garmin compatibles", "Relojes Garmin compatibles", "Compatible Garmin watches")}</h3>
          {t("El Glance i el Data Field funcionen en aquests 29 models.", "El Glance y el Data Field funcionan en estos 29 modelos.", "The Glance and the Data Field run on these 29 models.", "p")}
          <div class="families">{watch_list()}</div>
        </div>
      </div>
    </section>

    <section id="guia">
      <h2>{t("Guia d'ús", "Guía de uso", "How to use it")}</h2>
      {t("Primera configuració, en cinc passos.", "Primera configuración, en cinco pasos.", "First-time setup, in five steps.", "p", "lead")}
      <ol class="steps">
        <li><div>{t("<strong>Aparella el rellotge a Garmin Connect.</strong>", "<strong>Empareja el reloj en Garmin Connect.</strong>", "<strong>Pair your watch in Garmin Connect.</strong>")}</div></li>
        <li><div>{t("<strong>Instal·la el Glance i el Data Field</strong> de Glycosport des de Connect IQ.", "<strong>Instala el Glance y el Data Field</strong> de Glycosport desde Connect IQ.", "<strong>Install the Glycosport Glance and Data Field</strong> from Connect IQ.")}</div></li>
        <li><div>{t("<strong>Connecta la font de dades.</strong> iPhone: Ajustos → Connectar CareLink. Android: Ajustos → Font de dades → Accés a les notificacions.",
                    "<strong>Conecta la fuente de datos.</strong> iPhone: Ajustes → Conectar CareLink. Android: Ajustes → Fuente de datos → Acceso a las notificaciones.",
                    "<strong>Connect the data source.</strong> iPhone: Settings → Connect CareLink. Android: Settings → Data source → Notification access.")}</div></li>
        <li><div>{t("<strong>Tria el rellotge.</strong> iPhone: Ajustos → Garmin → Aparellar o canviar rellotge. A Android es fa servir el de Garmin Connect.",
                    "<strong>Elige el reloj.</strong> iPhone: Ajustes → Garmin → Emparejar o cambiar reloj. En Android se usa el de Garmin Connect.",
                    "<strong>Choose your watch.</strong> iPhone: Settings → Garmin → Pair or change watch. Android uses the one in Garmin Connect.")}</div></li>
        <li><div>{t("<strong>Revisa unitats i franja objectiu</strong> a Ajustos.", "<strong>Revisa unidades y rango objetivo</strong> en Ajustes.", "<strong>Check units and target range</strong> in Settings.")}</div></li>
      </ol>

      <div class="warn">
        <h3>{t("A l'iPhone, no tanquis Glycosport", "En el iPhone, no cierres Glycosport", "On iPhone, don't close Glycosport")}</h3>
        {t("Si el tanques lliscant-lo cap amunt al selector d'apps, iOS no deixa que el rellotge el torni a obrir i el rellotge deixa de rebre glucosa fins que tu obris l'app. Pots sortir-ne amb normalitat; només cal no tancar-lo del tot. Deixa també activada l'actualització en segon pla.",
           "Si lo cierras deslizándolo hacia arriba en el selector de apps, iOS no deja que el reloj lo vuelva a abrir y el reloj deja de recibir glucosa hasta que abras la app. Puedes salir de ella con normalidad; solo no la cierres del todo. Deja también activada la actualización en segundo plano.",
           "If you swipe it away in the app switcher, iOS won't let the watch reopen it, and the watch stops getting glucose until you open the app. Leaving it normally is fine; just don't close it completely. Keep Background App Refresh on as well.", "p")}
        {t("A Android pots tancar l'app. En alguns mòbils cal excloure Glycosport de l'optimització de bateria.",
           "En Android puedes cerrar la app. En algunos móviles hay que excluir Glycosport de la optimización de batería.",
           "On Android you can close the app. Some phones need Glycosport excluded from battery optimisation.", "p")}
      </div>

      <div class="guide-grid">
        <div>
          <h3>Glance</h3>
          {t("<ul><li>Obre'l des de l'esfera: demana la lectura al telèfon i mostra valor, tendència i «actualitzat fa X min».</li><li><b>Sense dades servidor</b> (iPhone): MiniMed Mobile fa estona que no puja dades. Revisa MiniMed Mobile, la cobertura o el Bluetooth de la bomba.</li><li><b>Obre Glycosport i comprova cobertura</b>: el telèfon fa més de 10 minuts que no respon.</li><li>A l'iPhone, Ajustos → Garmin activa l'actualització automàtica cada 5, 10, 15 o 30 minuts.</li></ul>",
             "<ul><li>Ábrelo desde la esfera: pide la lectura al teléfono y muestra valor, tendencia y «actualizado hace X min».</li><li><b>Sin datos servidor</b> (iPhone): MiniMed Mobile hace rato que no sube datos. Revisa MiniMed Mobile, la cobertura o el Bluetooth de la bomba.</li><li><b>Abre Glycosport y revisa cobertura</b>: el teléfono lleva más de 10 minutos sin responder.</li><li>En el iPhone, Ajustes → Garmin activa la actualización automática cada 5, 10, 15 o 30 minutos.</li></ul>",
             "<ul><li>Open it from the watch face: it asks the phone for the reading and shows value, trend and “updated X min ago”.</li><li><b>No server data</b> (iPhone): MiniMed Mobile hasn't uploaded for a while. Check MiniMed Mobile, signal or the pump's Bluetooth.</li><li><b>Open Glycosport and check signal</b>: the phone hasn't answered for over 10 minutes.</li><li>On iPhone, Settings → Garmin turns on automatic updates every 5, 10, 15 or 30 minutes.</li></ul>", "div")}
        </div>
        <div>
          <h3>{t("Data Field: anotar CH o insulina", "Data Field: anotar HC o insulina", "Data Field: log carbs or insulin")}</h3>
          {t("Afegeix-lo a una pantalla de dades de l'activitat. Per anotar:", "Añádelo a una pantalla de datos de la actividad. Para anotar:", "Add it to an activity data screen. To log an entry:", "p")}
          <div class="zones" aria-hidden="true">
            <div class="zone-row two"><div class="c">{t("CH", "HC", "Carbs")}</div><div class="i">{t("Insulina", "Insulina", "Insulin")}</div></div>
            <div class="zone-row three"><div>−</div><div>OK</div><div>+</div></div>
          </div>
          {t("Primer toc: meitat esquerra per a CH, dreta per a insulina. Després: terç esquerre resta, dret suma (5 g o 0,5 U) i el centre desa. Sense confirmar en 15 s, s'anul·la. Les quantitats inicials (10 g, 1 U) es canvien a la configuració del Data Field a Connect IQ.",
             "Primer toque: mitad izquierda para HC, derecha para insulina. Después: tercio izquierdo resta, derecho suma (5 g o 0,5 U) y el centro guarda. Sin confirmar en 15 s, se anula. Las cantidades iniciales (10 g, 1 U) se cambian en la configuración del Data Field en Connect IQ.",
             "First tap: left half for carbs, right half for insulin. Then: left third subtracts, right third adds (5 g or 0.5 U), centre saves. Unconfirmed after 15 s, it is cancelled. Starting amounts (10 g, 1 U) are set in the Data Field settings in Connect IQ.", "p", "zone-caption")}
        </div>
        <div>
          <h3>{t("Sessions", "Sesiones", "Sessions")}</h3>
          {t("<ul><li>Cada activitat feta amb el Data Field apareix a la pestanya Sessions.</li><li>Les anotacions de CH (taronja) i insulina (violeta) surten com a línies a la gràfica.</li><li>Pots canviar el nom, afegir o esborrar anotacions, comparar sessions i importar l'HRV d'un fitxer FIT.</li></ul>",
             "<ul><li>Cada actividad hecha con el Data Field aparece en la pestaña Sesiones.</li><li>Las anotaciones de HC (naranja) e insulina (violeta) salen como líneas en la gráfica.</li><li>Puedes cambiar el nombre, añadir o borrar anotaciones, comparar sesiones e importar la HRV de un archivo FIT.</li></ul>",
             "<ul><li>Every activity recorded with the Data Field shows up in the Sessions tab.</li><li>Carb (orange) and insulin (violet) entries appear as lines on the chart.</li><li>Rename, add or delete entries, compare sessions and import HRV from a FIT file.</li></ul>", "div")}
        </div>
        <div>
          <h3>{t("Exportar i importar", "Exportar e importar", "Export and import")}</h3>
          {t("<ul><li>Ajustos → Dades i exportació → Exportar sessions. Tria JSON complet (es pot tornar a importar) o CSV (per a fulls de càlcul).</li><li>Importar sessions (JSON) recupera una exportació, també d'un altre telèfon, sense duplicar res.</li><li>Els fitxers contenen glucosa i localització: comparteix-los només amb persones de confiança.</li></ul>",
             "<ul><li>Ajustes → Datos y exportación → Exportar sesiones. Elige JSON completo (se puede volver a importar) o CSV (para hojas de cálculo).</li><li>Importar sesiones (JSON) recupera una exportación, también de otro teléfono, sin duplicar nada.</li><li>Los archivos contienen glucosa y ubicación: compártelos solo con personas de confianza.</li></ul>",
             "<ul><li>Settings → Data and export → Export sessions. Choose full JSON (can be imported again) or CSV (for spreadsheets).</li><li>Import sessions (JSON) restores an export, also from another phone, without duplicates.</li><li>Files contain glucose and location: share them only with people you trust.</li></ul>", "div")}
        </div>
        <div>
          <h3>{t("Si alguna cosa no va", "Si algo no funciona", "If something isn't working")}</h3>
          {t("<ul><li>El rellotge no s'actualitza: obre Glycosport i comprova que Garmin Connect està connectat al rellotge.</li><li>Sessió de CareLink caducada: torna-la a connectar a Ajustos.</li><li>Per enviar-nos un problema des de l'iPhone: Ajustos → Sincronització → Registre i comparteix-lo. No conté valors de glucosa.</li></ul>",
             "<ul><li>El reloj no se actualiza: abre Glycosport y comprueba que Garmin Connect está conectado al reloj.</li><li>Sesión de CareLink caducada: vuelve a conectarla en Ajustes.</li><li>Para enviarnos un problema desde el iPhone: Ajustes → Sincronización → Registro y compártelo. No contiene valores de glucosa.</li></ul>",
             "<ul><li>The watch doesn't update: open Glycosport and check that Garmin Connect is connected to the watch.</li><li>CareLink session expired: connect it again in Settings.</li><li>To report a problem from iPhone: Settings → Sync → Log, then share it. It contains no glucose values.</li></ul>", "div")}
        </div>
      </div>
    </section>

    <section id="avis">
      <div class="disclaimer">{t(
        "Glycosport és informatiu i només de lectura. No controla la bomba, no calcula dosis i no substitueix les alarmes de MiniMed Mobile ni del sensor. La bomba i les seves alarmes són sempre la referència.",
        "Glycosport es informativo y solo de lectura. No controla la bomba, no calcula dosis y no sustituye las alarmas de MiniMed Mobile ni del sensor. La bomba y sus alarmas son siempre la referencia.",
        "Glycosport is informational and read only. It does not control the pump, calculate doses or replace MiniMed Mobile or sensor alarms. The pump and its alarms are always the reference.", "p")}</div>
    </section>
  </main>

  <footer>
    <span>{t("Contacte", "Contacto", "Contact")}: <span class="mail">glycosport@yogaiabcn.org</span></span>
    <span>{t("MiniMed, CareLink i Garmin són marques dels seus propietaris. Glycosport no hi està afiliat.",
             "MiniMed, CareLink y Garmin son marcas de sus propietarios. Glycosport no está afiliado a ellos.",
             "MiniMed, CareLink and Garmin are trademarks of their owners. Glycosport is not affiliated with them.")}</span>
  </footer>
</div>

<script>
(() => {{
  const codes = ["ca", "es", "en"];
  const stored = (() => {{ try {{ return localStorage.getItem("glycosport-lang"); }} catch (e) {{ return null; }} }})();
  const fromHash = codes.find(c => location.hash === "#" + c);
  const fromBrowser = (navigator.language || "").slice(0, 2);
  let lang = fromHash || stored || (codes.includes(fromBrowser) ? fromBrowser : "ca");

  const states = {{
    range:  {{ value: "128", color: "#FFFFFF", arrow: 45, age: {{ ca: "actualitzat fa 3 min", es: "actualizado hace 3 min", en: "updated 3 min ago" }}, ageColor: "#FFFFFF" }},
    high:   {{ value: "212", color: "#FF5500", arrow: 0,  age: {{ ca: "actualitzat fa 4 min", es: "actualizado hace 4 min", en: "updated 4 min ago" }}, ageColor: "#FFFFFF" }},
    low:    {{ value: "62",  color: "#FF0055", arrow: 90, age: {{ ca: "actualitzat fa 2 min", es: "actualizado hace 2 min", en: "updated 2 min ago" }}, ageColor: "#FFFFFF" }},
    silent: {{ value: "128", color: "#FFFFFF", arrow: 45, age: {{ ca: "Obre Glycosport<br>i comprova cobertura", es: "Abre Glycosport<br>y revisa cobertura", en: "Open Glycosport<br>and check signal" }}, ageColor: "#E8C547" }},
  }};
  let current = "range";
  const $ = id => document.getElementById(id);

  function paint() {{
    const s = states[current];
    const watch = $("watch");
    watch.style.setProperty("--v", s.color);
    watch.style.setProperty("--a", s.ageColor);
    $("w-value").textContent = s.value;
    $("w-arrow").style.transform = "rotate(" + s.arrow + "deg)";
    $("w-age").innerHTML = s.age[lang];
    document.querySelectorAll("[data-state]").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.state === current)));
  }}
  function setLang(next) {{
    lang = next;
    document.body.dataset.lang = lang;
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-set]").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.set === lang)));
    try {{ localStorage.setItem("glycosport-lang", lang); }} catch (e) {{}}
    paint();
  }}
  document.querySelectorAll("[data-set]").forEach(b => b.addEventListener("click", () => setLang(b.dataset.set)));
  document.querySelectorAll("[data-state]").forEach(b => b.addEventListener("click", () => {{ current = b.dataset.state; paint(); }}));
  setLang(lang);
}})();
</script>
"""

out = ROOT / "docs/guia.html"
out.write_text(HTML)
print(out, len(HTML))
