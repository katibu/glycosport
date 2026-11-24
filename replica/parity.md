# Paritat: MCP de Glycosport v0.5 respecte de l'MCP d'AthleteData

Data: 2026-11-24. Original vist només a les seves pàgines públiques (vegeu `recon.md`); no s'ha fet servir el servei.

## Veredicte

**Enviable per a ús propi, dins de l'abast triat.** Les 9 imprescindibles hi són i la puntuació de l'abast passa de 80. No és un substitut del producte original: comptant-ho tot, queda al 74.

| | Puntuació | Què compta |
| --- | --- | --- |
| Dins de l'abast | **88,5 / 100** | 26 funcions: lectura de Garmin i mètriques calculades |
| Comptant-ho tot | 74,2 / 100 | les 36, incloses les 10 deixades fora expressament |

Tres reserves sobre aquests números:

- **La taula afavoreix el clon.** La llista completa d'eines de lectura de l'original no és pública, i les 43 integracions i les 42 eines d'escriptura hi compten com a 4 files. Amb una fila per integració el 74 seria molt més baix.
- **La corba de potència i l'SpO2 compten com a fets** però només s'han provat amb dades fabricades: cap FIT real de l'usuari porta potència i el seu rellotge no mesura SpO2.
- **No s'ha passat cap ronda d'errors** (`/replica-test`). «Cap error greu obert» vol dir que no se n'ha buscat cap, no que no n'hi hagi.

Puntuació anterior (v0.4): 82,7 dins de l'abast i 69,4 comptant-ho tot.

## Funcions, per àrea (dins de l'abast)

| Àrea | Puntuació | Funcions |
| --- | --- | --- |
| recuperació | 100 | 7 |
| plataforma | 100 | 3 |
| càlcul | 82,4 | 9 |
| activitats | 81,2 | 4 |
| cos | 75,0 | 2 |
| context | 50,0 | 1 |

Falten, en ordre de construcció:

- [could] voltes de l'activitat
- [could] pes i composició corporal
- [could] corba de ritme
- [could] rècords personals
- [could] tendències i anomalies
- [could] cadència: a mitges, es llegeix però no es mostra
- [could] temps meteorològic: a mitges, només la temperatura del FIT

Deixades fora expressament (no puntuen): enviar entrenaments al rellotge, les altres 43 integracions, servidor allotjat amb OAuth, permisos de lectura i escriptura, webhook, risc de lesió, comprovació d'objectius, registre de menjar, calendari i apps de tercers, panell web. El motiu de cadascuna és a `features.csv`.

## Disposició

No s'ha fet. Un MCP no té pantalles pròpies: la interfície és la conversa del client. El panell de l'original demana un compte, que no s'ha creat, i el clon no en té.

## Comportament, flux a flux

| Flux | L'original | El clon | Arreglar o deixar |
| --- | --- | --- | --- |
| F01 Connectar | 4 passos al navegador: URL, iniciar sessió, acceptar, connectar Garmin | Crear la clau a Garmin, desar-la en un fitxer des del terminal, `claude mcp add`, exportar el JSON des de l'app | **Arreglat a la v0.5.** `python3 garmin.py clau` obre una finestra, comprova la clau amb Garmin i la desa. A la primera prova real, abans d'això, van caldre quatre intents i la clau va acabar escrita al xat. |
| F02 Càrrega de les últimes setmanes | una crida (`get_pmc_status`) | una crida (`carrega_entrenament`) | Deixar. |
| F03 «Com estic avui?» | dues crides i un veredicte («ready for quality») | una crida (`estat_avui`), sense veredicte | Deixar. Menys crides, i no recomanar és una decisió del projecte. |
| F04 Enviar una sessió al rellotge | sí, demanant permís | no es pot | Deixar: fora d'abast. |
| Frescor de Garmin | Garmin li envia les dades al cap de minuts de cada sincronització | les demana com a molt un cop per hora, quan es fa servir una eina | Deixar. |
| Frescor de la glucosa | no aplica (la llegeix d'altres apps) | exportació manual des de l'app; l'actual s'acaba el 3 d'octubre | **A mitges.** La v0.5 avisa a cada eina que l'exportació és vella i com exportar de nou. Continua sent el forat més gran: l'arranjament de debò és a les apps. |
| Garmin no respon o talla (429) | missatge de l'eina | la sessió porta `avis_garmin` amb el motiu (massa peticions, clau rebutjada, sense resposta) | **Arreglat a la v0.5.** |
| Sense clau o app no connectada | missatge amb enllaç per connectar | «Falta la clau personal de Garmin: desa-la a…» | Deixar. |
| Què recorda entre visites | historial al seu servidor | els FIT al disc; les dades diàries, en memòria fins que es reinicia | Deixar. |
| On funciona | qualsevol client, també web i mòbil | clients que arrenquen un servidor local (Claude Desktop, Claude Code) | Deixar: és la conseqüència de no allotjar dades de salut. |
| On viuen les dades | al seu servidor | a l'ordinador de l'usuari; només surten cap a Garmin i cap al client d'IA | Deixar. Avantatge. |
| Preu | 9 € al mes | gratuït | Deixar. Avantatge. |

## El que el clon té i l'original no

La resposta de la glucosa a cada sessió (inici, mínim, hipoglucèmies, efecte de cada CH o insulina) i els patrons que la creuen amb l'esforç i amb el son de la nit abans. A la documentació de l'original la glucosa és una mètrica corporal més. Aquesta és la raó perquè existeixi; sense ella seria una còpia més pobra.

## Les coses següents

De les cinc de l'informe anterior, quatre estan fetes a la v0.5 i una a mitges. Queden:

1. **Glucosa al dia sense exportar a mà.** Que les apps deixin l'exportació on l'ordinador la vegi en acabar cada sessió. És feina a l'iPhone i a l'Android, no a l'MCP.
2. **Comprovar amb dades reals** la corba de potència (cal un FIT amb potència) i l'SpO2 (cal un rellotge que en mesuri).
3. **Passar una ronda d'errors** (`/replica-test`).
4. De les opcionals, les que costen menys: mostrar la cadència (ja es llegeix) i les voltes de l'activitat.
