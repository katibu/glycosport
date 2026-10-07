# Glycosport MCP

Connecta un assistent d'IA (Claude) amb les sessions exportades de Glycosport
perquè puguis preguntar com ha respost la glucosa a l'esport.

Només descriu el que ha passat: no recomana dosis ni tractament.

## Què necessites

- Un ordinador amb **Python 3.9 o posterior**. Al Mac, si `python3` no hi és, el
  sistema t'oferirà instal·lar les eines de línia d'ordres d'Apple.
- Una exportació de Glycosport: a l'app, Ajustos → **Exportar sessions** → **JSON
  complet**. Desa-la a l'ordinador (per exemple a Baixades).
- Claude Desktop o Claude Code.

No cal instal·lar cap paquet: és un sol fitxer, `server.py`.

## On és la teva exportació

El servidor llegeix la variable `GLYCOSPORT_EXPORT`:

- Si és una **carpeta**, fa servir l'últim fitxer `glycosport-sessions*.json` que
  hi trobi. Per defecte és `~/Downloads`.
- Si és un **fitxer**, fa servir aquell.

Quan exportis de nou, només cal desar el fitxer nou a la mateixa carpeta.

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
| `llista_sessions` | Llista les sessions: id, nom, durada, esport, freqüència cardíaca, distància i desnivell. Es pot filtrar per dates. |
| `resposta_glucosa` | Per a una sessió: glucosa d'inici, final i mínima (i quan), ritme de canvi fins al mínim, temps en rang durant la sessió i l'hora següent, episodis per sota de 70 i la glucosa als 15 i 30 minuts de cada CH o insulina. |
| `sessio` | El mateix que `resposta_glucosa`, més la corba de glucosa minut a minut fins una hora després. |
| `compara_sessions` | La resposta de glucosa de diverses sessions alhora (per id o les últimes N). |

Franja en rang: 70–180 mg/dL.

## Exemples de preguntes

- «Llista les sessions d'aquest mes i digues en quines he baixat de 70.»
- «Com ha respost la glucosa a la caminada del 3 d'octubre?»
- «Compara les cinc últimes sessions: glucosa d'inici, mínim i temps en rang.»
- «Després dels CH que he anotat, quant ha pujat la glucosa als 30 minuts?»

## Privadesa

El servidor funciona a l'ordinador i només llegeix el fitxer que hi has desat. Quan
l'assistent fa servir una eina, el resultat (amb valors de glucosa) s'envia al
servei d'IA amb què parles, com qualsevol altra cosa que escrius a la conversa.

## Prova

```bash
python3 test_server.py
```
