# Glycosport MCP

Connecta un assistent d'IA (Claude) amb les sessions exportades de Glycosport i,
si vols, amb els fitxers FIT de Garmin, perquè puguis preguntar com ha respost la
glucosa a l'esport juntament amb la freqüència cardíaca, la temperatura, la
potència, l'HRV i la càrrega d'entrenament.

Només descriu el que ha passat: no recomana dosis ni tractament.

## Què necessites

- Un ordinador amb **Python 3.9 o posterior**. Al Mac, si `python3` no hi és, el
  sistema t'oferirà instal·lar les eines de línia d'ordres d'Apple.
- Una exportació de Glycosport: a l'app, Ajustos → **Exportar sessions** → **JSON
  complet**. Desa-la a l'ordinador (per exemple a Baixades).
- Claude Desktop o Claude Code.
- Opcional: els fitxers FIT de les activitats. A Garmin Connect, obre l'activitat →
  ⚙ → **Exporta l'original** (descarrega un .zip). Desa'ls a la mateixa carpeta que
  l'exportació de Glycosport, o a la carpeta que indiquis a `GLYCOSPORT_FIT`.

No cal instal·lar cap paquet: són quatre fitxers, `server.py`, `fit.py`, `garmin.py` i
`panell.py` (les gràfiques, opcional).
Amb la teva clau personal de Garmin (més avall) l'MCP baixa els FIT sol i llegeix les
dades diàries; sense clau, funciona igual amb els fitxers que hi desis a mà.

## On és la teva exportació

El servidor llegeix la variable `GLYCOSPORT_EXPORT`:

- Si és una **carpeta**, suma tots els fitxers `glycosport-sessions*.json` que hi
  trobi. Per defecte és `~/Downloads`.
- Si és un **fitxer**, fa servir només aquell.

Quan exportis de nou, desa el fitxer nou a la mateixa carpeta i **no esborris els
vells**: l'app només conserva el detall de la glucosa d'uns mesos, així que una
exportació antiga té sessions que una de nova ja no porta. Quan dos fitxers tenen la
mateixa lectura o sessió, compta la del més recent.

Altres variables (opcionals):

| Variable | Per a què | Per defecte |
|---|---|---|
| `GLYCOSPORT_FIT` | Carpeta amb els .fit o .zip de Garmin | La carpeta de l'exportació |
| `GLYCOSPORT_FC_MAX` | Freqüència cardíaca màxima, per a les zones i la càrrega | La que tens a Garmin Connect (amb la clau); si no, la més alta registrada |
| `GLYCOSPORT_FC_REPOS` | Freqüència cardíaca en repòs | La que tens a Garmin Connect (amb la clau); si no, 60 |

Un FIT s'uneix a la sessió de Glycosport que comença dins de ±3 minuts. Les
activitats de Garmin sense sessió de Glycosport també surten, amb la glucosa
d'aquelles hores si l'exportació la té.

## Claude Desktop

1. Obre Claude Desktop → Configuració → Desenvolupador → **Edita la configuració**.
   S'obre `claude_desktop_config.json`.
2. Afegeix-hi el servidor (canvia els camins pels teus):

```json
{
  "mcpServers": {
    "glycosport": {
      "command": "python3",
      "args": ["/Users/EL_TEU_USUARI/Documents/Glycosport/tools/glycosport-mcp/server.py"],
      "env": { "GLYCOSPORT_EXPORT": "/Users/EL_TEU_USUARI/Downloads" }
    }
  }
}
```

3. Tanca i torna a obrir Claude Desktop. A la conversa hi apareixeran les eines de
   Glycosport.

## Claude Code

```bash
claude mcp add glycosport --env GLYCOSPORT_EXPORT=$HOME/Downloads -- python3 /Users/EL_TEU_USUARI/Documents/Glycosport/tools/glycosport-mcp/server.py
```

## Eines

| Eina | Què fa |
|---|---|
| `llista_sessions` | Llista les sessions de Glycosport i les activitats dels FIT: id, nom, durada, esport, d'on surten les dades i nombre d'anotacions. Es pot filtrar per dates. |
| `resposta_glucosa` | Per a una sessió: glucosa d'inici, final i mínima (i quan), ritme de canvi fins al mínim, temps en rang durant la sessió i l'hora següent, episodis per sota de 70 i la glucosa als 15 i 30 minuts de cada CH o insulina. |
| `sessio` | El mateix que `resposta_glucosa`, més la corba de glucosa minut a minut fins una hora després. |
| `compara_sessions` | Glucosa i esforç de diverses sessions alhora (per id o les últimes N). |
| `carrega_entrenament` | Càrrega diària (TRIMP, calculada amb la freqüència cardíaca) i la seva evolució: forma física (CTL, 42 dies), fatiga (ATL, 7 dies) i equilibri (TSB). També el salt de càrrega: els últims 7 dies respecte de la mitjana setmanal de les 4 setmanes anteriors. |
| `dades_diaries` | Amb la clau personal de Garmin: per dia, hores i puntuació de son, son profund i REM, minuts despert, SpO2 de la nit, HRV nocturna i el seu estat, FC en repòs, respiració, estrès mitjà, Body Battery mínim i màxim, passos i minuts d'intensitat. Fins a 31 dies. |
| `estat_avui` | Amb la clau: l'HRV nocturna, el son i la FC en repòs d'avui al costat de la teva mitjana, mínim i màxim dels últims 30 dies, i la càrrega d'avui amb el salt de càrrega. No diu què has de fer. |
| `vo2max` | Amb la clau: l'evolució del VO2 màx que calcula Garmin, fins a un any. |
| `totals` | Totals per mes o per setmana: sessions, hores, quilòmetres, desnivell, càrrega i esports, i quantes sessions tenen glucosa i quantes una hipoglucèmia. Fins a 24 mesos. |
| `tendencies` | Amb la clau: mitjana per mes o per setmana de les hores i la puntuació de son, l'HRV nocturna, la FC en repòs, l'estrès i els passos. Fins a 12 mesos. |
| `metriques_garmin` | Amb l'exportació del compte de Garmin a la carpeta: per dia, la preparació per entrenar (Training Readiness) i el temps de recuperació, la càrrega aguda i crònica de Garmin i el seu rati, l'estat d'entrenament, la puntuació de resistència, les prediccions de cursa i l'aclimatació. Fins a un any. |
| `estat_dades` | Què ha llegit el servidor i d'on: cada exportació i fins quan té glucosa, quantes sessions tenen FIT o glucosa, si hi ha una exportació del compte de Garmin i fins quin dia, si Garmin accepta la clau i quan s'ha baixat per últim cop, quina FC màxima i en repòs es fa servir, i els avisos pendents. És on mirar quan falta alguna dada. |
| `corba_potencia` | La millor potència mitjana per durada (5 s, 30 s, 1, 5, 20 i 60 min) entre tots els FIT amb potència, i en quina sessió. Cal un mesurador de potència. |
| `patrons` | Entre sessions: com canvia la glucosa per hora segons la glucosa d'inici, la intensitat, la FC, la temperatura, l'HRV i els CH per hora; hipoglucèmies per franja de glucosa inicial. Amb l'exportació del compte de Garmin, també segons la preparació per entrenar, la recuperació i l'HRV setmanal d'aquell matí i la càrrega aguda del dia abans. |

A `resposta_glucosa`, `sessio` i `compara_sessions`, el bloc **esforç** inclou la FC
mitjana i màxima, els minuts per zona (percentatge de la FC màxima, com Garmin), el
TRIMP i la temperatura. Quan hi ha FIT, també hi afegeix la potència, el desacoblament
aeròbic (quant cau el ritme o la potència per batec de la primera a la segona
meitat), l'HRV (RMSSD inicial, final i mitjana) i l'efecte d'entrenament de Garmin.

`metriques_garmin` llegeix el que la clau personal no dona. Cal demanar l'exportació del
compte a garmin.com (Compte → Gestió de dades → Exporta les teves dades) i desar el `.zip`
que t'envien, sense descomprimir, a la carpeta dels FIT. És una foto del dia que la
demanes: per tenir dies més nous s'ha de tornar a demanar. D'aquest fitxer el servidor
només llegeix les mètriques; no en toca les dades del compte ni dels dispositius.
Amb l'exportació a la carpeta, cada sessió porta també un bloc **garmin_abans** (la
preparació, la recuperació i l'HRV setmanal d'aquell matí, i la càrrega aguda del dia
abans, perquè la del mateix dia ja compta la sessió), i `patrons` hi creua la glucosa.

Quan falta alguna cosa, les eines ho diuen: si l'exportació de Glycosport té la glucosa
més vella que les sessions («exporta de nou des de l'app»), o si Garmin no respon, talla
per massa peticions o ja no accepta la clau.

Totes les eines només llegeixen i estan marcades així per al client (`readOnlyHint`). L'únic
que el servidor escriu són els fitxers FIT que baixa a la carpeta.

Franja en rang: 70–180 mg/dL.

## Panell amb gràfiques

L'assistent pot dibuixar qualsevol gràfica si l'hi demanes. Si vols tenir-ne unes de
fixes sense demanar-les:

```bash
python3 /camí/a/Glycosport/tools/glycosport-mcp/panell.py
```

Desa `glycosport-panell.html` al costat de les exportacions i l'obre al navegador. Hi ha
el canvi de glucosa per hora de cada sessió segons la glucosa d'inici i la preparació de
Garmin, les mitjanes per franges, la corba de glucosa de les últimes sis sessions, les
hores d'esport per mes, la preparació, el son i l'HRV dels últims 90 dies, i les sessions
en una taula.

És una foto del moment: torna a executar l'ordre després de sessions noves. La pàgina no
carrega res d'internet i les dades no surten de l'ordinador. Fa servir les mateixes
variables d'entorn que el servidor.

## Exemples de preguntes

- «Llista les sessions d'aquest mes i digues en quines he baixat de 70.»
- «Com ha respost la glucosa a la caminada del 3 d'octubre?»
- «Compara les cinc últimes sessions: glucosa d'inici, mínim i temps en rang.»
- «Després dels CH que he anotat, quant ha pujat la glucosa als 30 minuts?»
- «Amb quina glucosa d'inici he tingut menys hipoglucèmies?»
- «Quan dormo menys de 7 hores, em baixa més la glucosa a les sessions?»
- «Quantes hores i quilòmetres he fet cada mes, i en quants hi ha hagut hipoglucèmies?»
- «Com han canviat el meu son i la meva HRV des de l'estiu?»
- «Quines dades tens meves i fins quan?»
- «Com estic avui respecte del meu habitual?»
- «Com ha evolucionat el meu VO2 màx aquest any?»
- «Com està la meva càrrega d'entrenament aquest mes? Les sessions amb més TRIMP per hora baixen més la glucosa?»

## La teva clau personal de Garmin (opcional)

Des de l'octubre del 2026 Garmin dona a cada usuari una clau personal, gratuïta i
només de lectura, per a les seves pròpies dades. Amb la clau desada, l'MCP:

- baixa sol els fitxers de les activitats dels últims 30 dies a la carpeta dels FIT
  (com a molt un cop per hora, quan fas servir una eina; els que ja hi són no es
  tornen a demanar);
- et dona les eines `dades_diaries` (son i les seves fases, HRV nocturna, FC en repòs,
  estrès, Body Battery), `estat_avui` i `vo2max`;
- afegeix a cada sessió la **nit abans** (hores i puntuació de son, HRV nocturna i FC
  en repòs) i la fa servir a `patrons`: glucosa per hora segons aquests valors, i
  sessions i hipoglucèmies per hores de son. Garmin arxiva cada nit al dia en què et
  despertes, o sigui que és el son del mateix dia de la sessió. Només per a sessions
  de l'últim any.

1. Crea la clau: entra a Garmin Connect al web i segueix els
   [passos de Garmin](https://developer.garmin.com/gc-developer-program/personal/personal-api/)
   (Personal API Key → Create Key). Garmin te la mostra una sola vegada. Llegeix les
   condicions que acceptes: la clau és només per a tu i per a eines que fas servir tu.
2. Desa-la amb aquesta ordre. S'obre una finestra: enganxa-hi la clau i prem Desa.
   Es comprova amb Garmin abans de desar-la, i no queda escrita al terminal ni al
   seu historial.

```bash
python3 garmin.py clau
```

3. Ja està: la propera vegada que facis una pregunta, l'MCP baixa les activitats.
   Per baixar-ne més dies enrere o veure què porta cada fitxer:

```bash
python3 garmin.py 365
```

Per a cada activitat diu què en llegeix l'MCP: registres, intervals R-R i resum. Per
veure el mateix d'un fitxer que has exportat a mà: `python3 garmin.py fitxer.zip`.

La clau és com una contrasenya: no l'escriguis a cap conversa amb l'assistent ni la
posis a `claude_desktop_config.json`. El servidor la llegeix del fitxer i l'envia
únicament a Garmin. La clau caduca (30 dies a un any, tu tries) i es pot esborrar a
Garmin Connect quan vulguis; quan caduca o l'esborres, l'MCP continua amb els fitxers
que ja té. Per tornar a no connectar-se a Garmin, esborra el fitxer de la clau.

La glucosa no és al FIT: el Data Field no hi escriu res. Sempre surt de l'exportació
de Glycosport.

## Privadesa

El servidor funciona a l'ordinador i llegeix els fitxers que hi has desat. Només si
hi ha una clau personal de Garmin es connecta a Garmin, i a ningú més, per llegir les
teves activitats i dades diàries. Quan
l'assistent fa servir una eina, el resultat (amb valors de glucosa) s'envia al
servei d'IA amb què parles, com qualsevol altra cosa que escrius a la conversa.

## Prova

```bash
python3 test_server.py
```
