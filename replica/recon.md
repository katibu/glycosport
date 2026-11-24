# Mapa de reconeixement: AthleteData MCP (servidor MCP allotjat)

Abast: les eines de lectura de dades de Garmin i les mètriques calculades (càrrega, recuperació, corbes). No el producte sencer.
Per a: l'MCP de Glycosport (`tools/glycosport-mcp/`), local, d'un sol usuari, amb la glucosa com a eix.
Data: 2026-11-24

Només fonts públiques, llegides a mà. No s'ha creat cap compte ni s'ha fet servir el servei.

**Condicions d'AthleteData:** prohibeixen fer servir el servei «to build a competing product» i copiar-ne la sortida. Per això la prova de 7 dies que hi havia al PLAN (posar-lo al costat del nostre MCP per decidir què copiar) no s'ha de fer amb aquesta finalitat. Aquest mapa surt de les pàgines públiques i res més.

## Fonts

| # | font | URL | notes |
| --- | --- | --- | --- |
| 1 | pàgina del producte | https://www.athletedata.health/mcp | posicionament, preu, preguntes freqüents, tres noms d'eines a la demo |
| 2 | documentació de l'MCP | https://www.athletedata.health/mcp/docs | instal·lació, permisos, què llegeix, les 42 eines d'escriptura |
| 3 | guia Garmin Personal API | https://www.athletedata.health/guides/garmin-personal-api-claude-chatgpt | què diuen que falta en un MCP propi; sis noms d'eines de càlcul |
| 4 | integració Garmin | https://www.athletedata.health/integrations/garmin | quines dades de Garmin fan servir |
| 5 | condicions | https://www.athletedata.health/terms | clàusula de producte competidor |
| 6 | API personal de Garmin (Swagger) | https://developer.garmin.com/gc-developer-program/personal/swagger-docs/ | el que nosaltres podem llegir: 26 punts de lectura |

No consultat: registre de canvis (no n'hi ha de públic), vídeos, cap compte.

## Bucle central

L'usuari connecta les seves apps un cop i després pregunta al seu Claude o ChatGPT pel seu entrenament; l'MCP respon amb dades reals i mètriques ja calculades, i pot enviar un entrenament al rellotge.

## Pantalles

Un MCP no té pantalles pròpies: la interfície és la conversa. Les superfícies són aquestes; no s'ha desat cap captura.

| ID | superfície | com s'hi arriba | propòsit | parts clau | estats vistos |
| --- | --- | --- | --- | --- | --- |
| S01 | pàgina del producte | /mcp | vendre i explicar | demo de conversa amb crides d'eina, preu, preguntes | omplert |
| S02 | documentació | /mcp/docs | instal·lar i entendre permisos | URL del servidor, llista d'eines d'escriptura | omplert |
| S03 | consentiment OAuth | des de Claude, en connectar | triar lectura o lectura i escriptura | compte, permisos | no vist (cal compte) |
| S04 | pàgina d'integracions | panell, cal compte | connectar Garmin i altres | una fila per app | no vist |
| S05 | panell d'analítica | panell, cal compte | veure les mateixes mètriques | càrrega, forma, HRV | no vist |
| S06 | la conversa | Claude, ChatGPT, Cursor | preguntar i rebre resposta | crides d'eina visibles | omplert (demo), app no connectada, subscripció inactiva (descrits a S02) |

## Fluxos

```
F01 Connectar
    S02 -> afegir la URL com a connector -> S03 iniciar sessió i acceptar -> S04 connectar Garmin
    passos: 4
    casos límit: compte equivocat, subscripció inactiva, cap app connectada
    El nostre: desar la clau de Garmin en un fitxer + `claude mcp add`. 2 passos, però a mà.

F02 «Com ha canviat la meva càrrega en 6 setmanes?»
    S06 -> get_pmc_status -> resposta
    El nostre: carrega_entrenament. Ja hi és.

F03 «Estic prou recuperat per a demà?»
    S06 -> get_readiness_today + get_pmc_status -> resposta
    El nostre: dades_diaries + carrega_entrenament, en dues crides i sense comparar amb la línia base.

F04 «Fes la sessió de dijous i envia-la al rellotge»
    S06 -> push_workout_to_watch (demana permís) -> rellotge
    El nostre: impossible amb la clau personal (sense Training API).
```

## Components

Les «peces repetides» d'un MCP són convencions de les eines, no botons.

| component | variants | estats | on |
| --- | --- | --- | --- |
| eina de lectura | per dia, per interval, per activitat | dades, sense dades, app no connectada | totes |
| eina d'escriptura | afegeix, canvia, esborra | demana permís, permesa sempre, no oferta sense el permís d'escriptura | 42 eines |
| etiqueta de l'eina | només lectura, escriptura | | totes |
| permís de la connexió | `mcp:read`, `mcp:write` | concedit, revocat a l'instant | S03 |
| missatge d'app no connectada | amb enllaç per connectar-la | | eines d'apps absents |

## Model de dades inferit

```
Activity      id, source, sport, start, duration, distance, laps[], streams{hr, pace, power, cadence}
              evidència: S02 «activities, laps, heart rate, pace, power and cadence streams»
              confiança: alta

DailyRecovery date, sleep_hours, sleep_stages, sleep_score, hrv, resting_hr, readiness, stress, respiration
              evidència: S02 «Recovery», font 4
              confiança: alta

Body          date, weight, body_composition, blood_pressure, blood_glucose
              evidència: S02 «Body». La glucosa hi surt com una mètrica corporal més, no creuada amb les sessions.
              confiança: mitjana

LoadDay       date, ctl, atl, tsb, load_flag, injury_risk
              evidència: get_pmc_status, get_load_flag, get_injury_risk (font 3)
              confiança: alta per a CTL/ATL/TSB; el càlcul dels avisos és una suposició

Curve         kind (power | pace), duration_s -> best_value, period
              evidència: get_power_curve, get_pace_curve
              confiança: alta

Thresholds    ftp, hr_zones, units
              evidència: set_ftp, set_thresholds, set_units
              confiança: alta

Connection    source, scopes (read | write), status
              evidència: S02 permisos
              confiança: alta
```

Relacions: Usuari 1-n Connection; Connection 1-n Activity i DailyRecovery; LoadDay i Curve es calculen de totes les Activity.

## Taula de funcions

Vegeu `features.csv`. Must: 9, should: 8, could: 9, skip: 10.

El que té Glycosport i l'original no: la resposta de la glucosa a cada sessió (inici, mínim, hipoglucèmies, efecte de cada CH o insulina) i els patrons que la creuen amb l'esforç i amb el son. Això no es replica; és la raó de ser del nostre.

## Fora d'abast (no es pot o no s'ha de copiar)

- **Enviar entrenaments al rellotge.** Demana la Training API, que només és als nivells d'empresa de Garmin.
- **Les altres 43 integracions.** Són acords i OAuth amb cada servei; l'usuari de Glycosport porta Garmin i una bomba o un sensor.
- **Servidor allotjat amb OAuth.** Guardar dades de salut d'altres persones porta obligacions legals i cost. El nostre corre a l'ordinador de l'usuari i la clau de Garmin és, per condicions, només per a un mateix.
- **Lliurament per webhook de Garmin.** Nivell d'empresa; nosaltres només podem demanar.
- **Risc de lesió i «comprovació d'objectius».** Són consells; el nostre MCP és només descriptiu.
- **Textos, noms d'eina, marca i panell.** Són seus. Els noms de les nostres eines continuen en català.

## Mida

Superfícies 6, fluxos 4, entitats 7. Parts difícils: la corba de potència (cal llegir tots els FIT), una línia base per dir «avui respecte del teu habitual» sense que sigui un consell, i el límit de 100 peticions seguides de Garmin. Mida: **S** per a la part «should» (unes quantes eines sobre dades que ja llegim).
