# Paritat: MCP de Glycosport v0.7 respecte del «Garmin MCP» de Glama

Data: 2026-11-24. Taula: `features-garmin-mcp.csv`.

## Quin original

A Glama hi ha desenes de servidors MCP de Garmin (68 resultats a la cerca). He triat el que es diu **Garmin MCP**, de colincooperio: codi obert (MIT), 28 eines i 5 preguntes preparades, actualitzat ahir, i l'únic dels primers que fa servir **la mateixa clau personal oficial de Garmin que nosaltres**. Gairebé tots els altres entren amb usuari i contrasenya per la via no oficial, que Garmin talla, i hi afegeixen escriure entrenaments al rellotge.

Font: [la seva pàgina a Glama](https://glama.ai/mcp/servers/colincooperio/garmin-mcp) (descripció i llista d'eines). No n'he llegit el codi ni l'he instal·lat; el que fa cada eina ho dedueixo del nom i de la descripció.

## Veredicte

**No és un substitut d'aquell servidor, i no ho ha de ser.** Com a servidor de dades de Garmin, el nostre és al 68 % (61,5 % abans de la v0.7). Són dos productes diferents: ell respon preguntes sobre el teu Garmin; el nostre diu què ha fet la glucosa a cada sessió i fa servir Garmin per donar-hi context.

| | Puntuació |
| --- | --- |
| Funcions (32 comptades) | **68,0 / 100** |
| Imprescindibles | 8 de 9 |
| Comptant també la versió al núvol, deixada fora | 66,9 / 100 |

Segons la regla de l'eina, amb una imprescindible a mitges el resultat és «no enviable» com a clon. La que falla és creuar el son amb el rendiment: el nostre el creua amb la glucosa, no amb el ritme.

Per àrea: cos 8, plataforma 53, activitats 75, recuperació 88.

## On ens guanya

- **Instal·lar-lo.** A Claude Desktop és un fitxer i un clic, i la clau va al clauer del sistema. Amb altres clients, una sola ordre sense baixar res. El nostre demana clonar el repositori, registrar-lo a mà, desar la clau amb una ordre i exportar la glucosa des de l'app.
- **Mesos sencers.** Ja no: la v0.7 hi afegeix `totals` i `tendencies`. Només hi falta el ritme mitjà als totals.
- **Detall de l'activitat.** Parcials per quilòmetre i millors marques. El nostre dona zones, desacoblament i potència, però no parcials ni voltes.
- **Dades del cos.** Pes, hidratació, nutrició, cicle menstrual, edat de forma física: sis eines, i el nostre gairebé cap.
- **On funciona.** Té una versió al núvol, al compte de Cloudflare de cada usuari, que serveix al mòbil i al web. El nostre només funciona en clients d'ordinador.

## On guanyem nosaltres

No puntuen, perquè l'original no ho té: la glucosa de cada sessió creuada amb l'esforç i el son, la càrrega d'entrenament (CTL, ATL, TSB) amb el salt de càrrega, el VO2 màx, la corba de potència, l'eina d'estat de les dades, i els fitxers FIT desats al disc.

## Comportament

| Flux | L'original | El nostre | Arreglar o deixar |
| --- | --- | --- | --- |
| Posar-lo en marxa | 1 minut: un clic i enganxar la clau | clonar, registrar, ordre de la clau, exportar des de l'app | **Arreglar:** és la diferència més gran per a qualsevol que no sigui tu |
| Frescor | demana a Garmin a cada pregunta | Garmin cada hora; la glucosa, exportant a mà | Arreglar la glucosa (és a les apps) |
| Clau | al clauer del sistema | en un fitxer amb permisos privats | Deixar: és on la busca també el client oficial de Garmin |
| Si Garmin falla | no ho sé (no l'he fet servir) | avís amb el motiu | Deixar |
| Idioma | l'assistent respon en el de l'usuari | noms d'eines i camps en català | A valorar si es publica fora |

## Les coses següents

Fetes a la v0.7: les tendències de mesos i els totals per setmana i mes. Queden:

1. **Instal·lació d'una ordre o d'un clic.** Empaquetar el servidor perquè no calgui clonar el repositori.
2. **Parcials per quilòmetre i voltes** a l'anàlisi d'una sessió, amb la glucosa de cada tram: això sí que seria nostre.
3. **Cicle menstrual i nutrició de Garmin**, perquè totes dues coses poden moure la glucosa. És el que té més sentit de la part del cos.

No recomano perseguir la resta de la part del cos (pes, hidratació, edat de forma física): fa pujar el número i no acosta el producte al que ha de fer.
