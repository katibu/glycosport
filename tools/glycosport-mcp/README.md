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

No cal instal·lar cap paquet: són dos fitxers, `server.py` i `fit.py`.

## On és la teva exportació

El servidor llegeix la variable `GLYCOSPORT_EXPORT`:

- Si és una **carpeta**, fa servir l'últim fitxer `glycosport-sessions*.json` que
  hi trobi. Per defecte és `~/Downloads`.
- Si és un **fitxer**, fa servir aquell.

Quan exportis de nou, només cal desar el fitxer nou a la mateixa carpeta.

Altres variables (opcionals):

| Variable | Per a què | Per defecte |
|---|---|---|
| `GLYCOSPORT_FIT` | Carpeta amb els .fit o .zip de Garmin | La carpeta de l'exportació |
| `GLYCOSPORT_FC_MAX` | Freqüència cardíaca màxima, per a les zones i la càrrega | La més alta registrada |
| `GLYCOSPORT_FC_REPOS` | Freqüència cardíaca en repòs | 60 |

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
| `carrega_entrenament` | Càrrega diària (TRIMP, calculada amb la freqüència cardíaca) i la seva evolució: forma física (CTL, 42 dies), fatiga (ATL, 7 dies) i equilibri (TSB). |
| `patrons` | Entre sessions: com canvia la glucosa per hora segons la glucosa d'inici, la intensitat, la FC, la temperatura, l'HRV i els CH per hora; hipoglucèmies per franja de glucosa inicial. |

A `resposta_glucosa`, `sessio` i `compara_sessions`, el bloc **esforç** inclou la FC
mitjana i màxima, els minuts per zona (percentatge de la FC màxima, com Garmin), el
TRIMP i la temperatura. Quan hi ha FIT, també hi afegeix la potència, el desacoblament
aeròbic (quant cau el ritme o la potència per batec de la primera a la segona
meitat), l'HRV (RMSSD inicial, final i mitjana) i l'efecte d'entrenament de Garmin.

Franja en rang: 70–180 mg/dL.

## Exemples de preguntes

- «Llista les sessions d'aquest mes i digues en quines he baixat de 70.»
- «Com ha respost la glucosa a la caminada del 3 d'octubre?»
- «Compara les cinc últimes sessions: glucosa d'inici, mínim i temps en rang.»
- «Després dels CH que he anotat, quant ha pujat la glucosa als 30 minuts?»
- «Amb quina glucosa d'inici he tingut menys hipoglucèmies?»
- «Com està la meva càrrega d'entrenament aquest mes? Les sessions amb més TRIMP per hora baixen més la glucosa?»

No es connecta al compte de Garmin Connect: des del març del 2026 Garmin bloqueja
els programes no oficials que hi entren. Les dades de Garmin arriben pels fitxers FIT
que tu descarregues.

## Privadesa

El servidor funciona a l'ordinador i només llegeix el fitxer que hi has desat. Quan
l'assistent fa servir una eina, el resultat (amb valors de glucosa) s'envia al
servei d'IA amb què parles, com qualsevol altra cosa que escrius a la conversa.

## Prova

```bash
python3 test_server.py
```
