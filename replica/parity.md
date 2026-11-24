# Paritat: MCP de Glycosport v0.4 respecte de l'MCP d'AthleteData

Data: 2026-11-24. Original vist només a les seves pàgines públiques (vegeu `recon.md`); no s'ha fet servir el servei.

## Veredicte

**Enviable per a ús propi, dins de l'abast triat.** Les 9 imprescindibles hi són i la puntuació de l'abast passa de 80. No és un substitut del producte original: comptant-ho tot, queda al 69.

| | Puntuació | Què compta |
| --- | --- | --- |
| Dins de l'abast | **82,7 / 100** | 26 funcions: lectura de Garmin i mètriques calculades |
| Comptant-ho tot | 69,4 / 100 | les 36, incloses les 10 deixades fora expressament |

Tres reserves sobre aquests números:

- **La taula afavoreix el clon.** La llista completa d'eines de lectura de l'original no és pública, i les 43 integracions i les 42 eines d'escriptura hi compten com a 4 files. Amb una fila per integració el 69 seria molt més baix.
- **La corba de potència compta com a feta** però només s'ha provat amb fitxers fabricats: cap FIT real de l'usuari porta potència.
- **No s'ha passat cap ronda d'errors** (`/replica-test`). «Cap error greu obert» vol dir que no se n'ha buscat cap, no que no n'hi hagi.

La v0.4 encara no té commit ni és a `main`: el que corre a Claude és la v0.3.

## Funcions, per àrea (dins de l'abast)

| Àrea | Puntuació | Funcions |
| --- | --- | --- |
| recuperació | 86,7 | 7 |
| plataforma | 85,7 | 3 |
| càlcul | 82,4 | 9 |
| activitats | 81,2 | 4 |
| cos | 75,0 | 2 |
| context | 50,0 | 1 |

Falten, en ordre de construcció:

- [should] historial llarg de Garmin: a mitges, `garmin.py` s'atura a 99 activitats
- [could] voltes de l'activitat
- [could] pes i composició corporal
- [could] corba de ritme
- [could] rècords personals
- [could] tendències i anomalies
- [could] passos i minuts d'intensitat (ja venen a la resposta que demanem)
- [could] respiració i SpO2 (ja venen a la resposta que demanem)
- [could] cadència: a mitges, es llegeix però no es mostra
- [could] temps meteorològic: a mitges, només la temperatura del FIT

Deixades fora expressament (no puntuen): enviar entrenaments al rellotge, les altres 43 integracions, servidor allotjat amb OAuth, permisos de lectura i escriptura, webhook, risc de lesió, comprovació d'objectius, registre de menjar, calendari i apps de tercers, panell web. El motiu de cadascuna és a `features.csv`.

## Disposició

No s'ha fet. Un MCP no té pantalles pròpies: la interfície és la conversa del client. El panell de l'original demana un compte, que no s'ha creat, i el clon no en té.

## Comportament, flux a flux

| Flux | L'original | El clon | Arreglar o deixar |
| --- | --- | --- | --- |
| F01 Connectar | 4 passos al navegador: URL, iniciar sessió, acceptar, connectar Garmin | Crear la clau a Garmin, desar-la en un fitxer des del terminal, `claude mcp add`, exportar el JSON des de l'app | **Arreglar.** A la primera prova real van caldre quatre intents per desar la clau i va acabar escrita al xat. Cal una ordre que la demani en una finestra. |
| F02 Càrrega de les últimes setmanes | una crida (`get_pmc_status`) | una crida (`carrega_entrenament`) | Deixar. |
| F03 «Com estic avui?» | dues crides i un veredicte («ready for quality») | una crida (`estat_avui`), sense veredicte | Deixar. Menys crides, i no recomanar és una decisió del projecte. |
| F04 Enviar una sessió al rellotge | sí, demanant permís | no es pot | Deixar: fora d'abast. |
| Frescor de Garmin | Garmin li envia les dades al cap de minuts de cada sincronització | les demana com a molt un cop per hora, quan es fa servir una eina | Deixar. |
| Frescor de la glucosa | no aplica (la llegeix d'altres apps) | exportació manual des de l'app; l'actual s'acaba el 3 d'octubre | **Arreglar.** És el forat més gran del bucle central: les sis sortides de novembre no tenen glucosa. |
| Garmin no respon o talla (429) | missatge de l'eina | les sessions surten sense la nit abans i sense cap avís | **Arreglar.** Dir que falta i per què. |
| Sense clau o app no connectada | missatge amb enllaç per connectar | «Falta la clau personal de Garmin: desa-la a…» | Deixar. |
| Què recorda entre visites | historial al seu servidor | els FIT al disc; les dades diàries, en memòria fins que es reinicia | Deixar. |
| On funciona | qualsevol client, també web i mòbil | clients que arrenquen un servidor local (Claude Desktop, Claude Code) | Deixar: és la conseqüència de no allotjar dades de salut. |
| On viuen les dades | al seu servidor | a l'ordinador de l'usuari; només surten cap a Garmin i cap al client d'IA | Deixar. Avantatge. |
| Preu | 9 € al mes | gratuït | Deixar. Avantatge. |

## El que el clon té i l'original no

La resposta de la glucosa a cada sessió (inici, mínim, hipoglucèmies, efecte de cada CH o insulina) i els patrons que la creuen amb l'esforç i amb el son de la nit abans. A la documentació de l'original la glucosa és una mètrica corporal més. Aquesta és la raó perquè existeixi; sense ella seria una còpia més pobra.

## Les cinc coses següents

1. **Glucosa al dia.** Que l'exportació de Glycosport no depengui de fer-la a mà (o, com a mínim, avisar quan és més vella que les activitats).
2. **Una ordre per desar la clau de Garmin** en una finestra, sense porta-retalls ni terminal.
3. **Avisar quan falten dades de Garmin** per un error o pel límit de peticions, en lloc de callar.
4. **Paginar l'historial** més enllà de 99 activitats, esperant quan Garmin respon 429.
5. **Respiració, SpO2, passos i minuts d'intensitat:** ja venen a la resposta que es demana; només cal mostrar-los.

A part: comprovar la corba de potència amb un FIT real que en porti.
