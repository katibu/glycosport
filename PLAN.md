# Pla d'execució

## Fase 0 — Preparació

- [x] Crear l'estructura local del projecte.
- [x] Definir el model mínim i el contracte versionat.
- [x] Afegir dades de prova fictícies.
- [x] Instal·lar i verificar Xcode complet.
- [x] Instal·lar i verificar Connect IQ SDK 9.2.0 i SDK de l'Enduro 3.
- [x] Crear el target iOS (ara `Glycosport`, bundle ID intern `com.katibu.glycogephyra`).
- [x] Afegir Garmin Connect IQ Companion App SDK 1.8.0 al target iOS.

## PoC 1 — iPhone ↔ Garmin

- [x] Implementar l'enviament d'una lectura fictícia des de l'iPhone.
- [x] Implementar la recepció, validació i persistència al Garmin.
- [x] Mostrar valor, tendència, antiguitat i estat obsolet al Data Field.
- [x] Validar el flux complet en un iPhone i un Enduro 3 físics.
- [x] Validar manualment CareLink → iPhone → Enduro 3 amb una lectura real.
- [x] Persistir de manera segura l’últim dispositiu Garmin seleccionat.
- [x] Bloquejar l’enviament de lectures de més de 10 minuts.
- [x] Afegir l’acció manual «Actualitzar i enviar al Garmin».
- [x] Redissenyar la lectura principal: valor gran, barra de frescor, avís sense cobertura i camí de la dada (bomba → MiniMed Mobile → CareLink → iPhone → Garmin).
- [x] Redissenyar el Data Field amb quatre estats (recent, retardada, obsoleta, sense dades) i unitats mmol/L.
- [ ] Validar visualment el Data Field i el Glance nous a l'Enduro 3.
- [x] Escriure opcionalment a Apple Salut la glucosa de CareLink i el CH i la insulina de les sessions, sense duplicats i esborrant les anotacions eliminades.
- [x] Comprovar a l'iPhone si MiniMed Mobile escriu glucosa a Apple Salut: no ho fa (només hi apareix Glycosport), així que Salut no és una font sense Internet.
- [x] Aplicar el disseny: fons fosc, targetes, pantalla Ara i barra pròpia de pestanyes (Ara, Sessions, Ajustos) en lloc de la barra de vidre del sistema.
- [x] Tipografia IBM Plex (OFL) a tota l'app i Ajustos amb CareLink, Garmin, Apple Salut, unitats, franja de la gràfica, sincronització, dades i versió.
- [ ] Afegir ACK, número de seqüència i retry limitat.
- [x] Llegir CareLink automàticament just després de cada pujada de MiniMed Mobile (cicle de 5 min) i enviar al Garmin cada lectura nova.
- [x] Afegir refresc oportunista en segon pla (BGAppRefreshTask) i un registre de sincronització sense valors de glucosa per mesurar-lo.
- [ ] Provar desconnexió, reconnexió i iPhone bloquejat, i revisar el registre de sincronització després d'una nit i d'una activitat.
- [ ] Fer una prova d'activitat de dues hores i registrar latència i bateria.

## PoC 2 — CareLink controlat

- [x] Comprovar el flux Auth0/PKCE actual de CareLink Espanya sense incorporar secrets.
- [x] Afegir login web oficial, verificació de sessió i token al Keychain.
- [x] Validar la sessió desada en iniciar, conservar-la davant errors temporals i distingir una sessió caducada.
- [x] Restaurar automàticament l’últim Garmin seleccionat i afegir un reintent limitat d’enviament.
- [x] Afegir sincronització automàtica configurable del Glance amb esdeveniments temporals Garmin.
- [x] Reconciliar fins a 24 hores d’historial CareLink amb les sessions Garmin registrades sense connexió.
- [x] Fer navegables horitzontalment les gràfiques llargues i prioritzar visualment la glucosa.
- [x] Rehidratar i rotar token i cookies CareLink entre Keychain, URLSession i WKWebView.
- [x] Afegir desament opcional de la identificació CareLink amb consentiment explícit, protecció Keychain i presència de l’usuari.
- [x] Permetre canviar o eliminar la identificació desada i emplenar assistidament el web oficial de CareLink.
- [x] Validar la identificació al web oficial abans de desar-la i permetre mostrar-la només després de l'accés protegit.
- [x] Mostrar visualment si la identificació està desada i condicionar les accions de connexió i modificació a aquest estat.
- [x] Agrupar les accions sensibles de CareLink en un acordió i confirmar abans d'eliminar les dades desades.
- [x] Fusionar la mostra provisional sense hora d'inici amb la sessió Garmin definitiva per evitar duplicats buits.
- [x] Fer l'eliminació de la identificació CareLink amb lliscament lateral i confirmació, com a les sessions.
- [x] Fusionar també la mostra final Garmin sense hora d'inici després de pauses i fer visible el control lliscant d'eliminació CareLink.
- [x] Recuperar automàticament l'historial CareLink en obrir Sessions i completar la glucosa d'activitats Garmin registrades sense connexió.
- [x] Incloure la glucosa recuperada posteriorment als exports CSV/JSON i no repetir la sessió destacada a la llista general.
- [x] Fusionar el missatge final Garmin amb temporitzador reiniciat a zero amb la seva sessió real.
- [x] Excloure els missatges finals Garmin redundants dels exports CSV i JSON.
- [x] Permetre anomenar sessions, mostrar inici/final complets i exportar nom, interval i glucosa reconciliada.
- [x] Mostrar glucosa real i franja 70–180 a la gràfica combinada i diagnosticar l'interval històric retornat per CareLink.
- [x] Verificar credencials noves de CareLink en una sessió web neta, sense reutilitzar una autenticació anterior.
- [x] Fer que la gràfica principal prioritzi la sèrie de glucosa de l'última resposta CareLink, sense barrejar descàrregues locals acumulades.
- [x] Fixar la gràfica principal a una finestra mòbil de 24 h i mostrar-ne l'interval exacte sense retallar les etiquetes horàries.
- [x] Separar la lectura periòdica recent de l’historial Dashboard de CareLink i recuperar fins a 30 dies per a l’interval exacte de cada sessió Garmin.
- [x] Enviar token i galetes SSO a totes les crides CareLink i rebutjar renovacions falses que no allarguen la caducitat del JWT.
- [x] Carregar i enviar automàticament la identificació CareLink desada, capturar la sessió durant les redireccions i impedir bucles de login.
- [x] Separar la recuperació històrica de les actualitzacions periòdiques, mostrar-ne el progrés i persistir el resultat per a sessions i exportacions.
- [x] Explorar HRV SDNN de Salut i descartar-la com a dependència obligatòria perquè Garmin Connect no hi està necessàriament sincronitzat.
- [x] Adoptar el nom Glycosport (visible, projecte Xcode, target i carpetes) mantenint els identificadors interns per compatibilitat.
- [x] Validar HRV RMSSD al Data Field i retirar el listener directe en confirmar que l'Enduro 3 el denega; mantenir el model preparat per a Garmin Connect Health API/FIT.
- [x] Consolidar funcionalitats, arquitectura, decisions i full de ruta a `docs/architecture.md` i aquest pla.
- [x] Unificar la paleta de les gràfiques: glucosa blava, intensitat ambre, desnivell verd i pols magenta.
- [x] Reforçar el contrast de totes les corbes amb colors adaptatius clar/fosc, opacitat completa i patrons de línia diferenciats.
- [x] Afegir anotacions manuals de CH i insulina per sessió, persistents, visibles als gràfics i exportables.
- [x] Afegir registre ràpid de CH/insulina amb `InputDelegate.onTap()`, selector de quantitat per terços i confirmació central.
- [x] Conservar tota la finestra històrica retornada per CareLink i reutilitzar-la localment per completar altres sessions sense repetir la descàrrega.
- [x] Sincronitzar automàticament els 30 dies disponibles cada sis hores i conservar sense caducitat la glucosa vinculada a sessions Garmin.
- [x] Arxivar la glucosa dins de cada sessió, limitar la cau general a 30 dies i demanar confirmació abans de purgar sessions de més de tres mesos.
- [x] Afegir CareLink Connect (Auth0 + PKCE + refresh token rotat) com a connexió opcional que es renova sense navegador, també en segon pla.
- [x] Validar el login de CareLink Connect en un iPhone físic amb el compte de pacient i llegir-ne les dades (camp `timestamp`, hores correctes: lectura 225–357 s abans de la pujada).
- [ ] Validar la renovació de CareLink Connect després de 24 h i d'una setmana (ara és l'única connexió; la sessió web es va treure el 23 d'octubre de 2026).
- [ ] Validar el login i el 2FA en un iPhone físic.
- [ ] Crear una fixture anonimitzada a partir d'una resposta validada.
- [ ] Mapar la resposta a `GlucoseReading`.
- [ ] Mesurar renovació de token, errors i latència.

## Condició de pas

No s'inicia la integració CareLink fins que el PoC iPhone ↔ Garmin funcioni de manera repetible amb dades fictícies.

## Android — font local (ADR-008)

- [ ] Prova de concepte: llegir la notificació de MiniMed Mobile a Android (glucosa, tendència, hora, pantalla bloquejada, estalvi de bateria).
- [ ] Decidir si la via local és viable segons el resultat de la prova.
- [x] Esquelet d'app Android (Kotlin, Compose, IBM Plex) amb lector de notificacions, mateixa frescor i mateix contracte Garmin; circuit provat a l'emulador amb una notificació de prova.
- [x] Sessions a Android com a l'iPhone: telemetria i anotacions del Data Field, agrupació, classificació, CH/insulina amb resposta de glucosa, corbes, comparatives i exportació CSV/JSON.
- [ ] Provar-la en un Android real amb MiniMed Mobile i ajustar el lector al format real.
- [ ] Font opcional: lectures difoses localment per xDrip+.
- [x] Distingir el color del CH (taronja) del desnivell (verd) a les gràfiques de sessions, a iOS i Android.

## Usuaris

- [x] Guia d'usuari de l'app, el Glance i el Data Field: [`docs/guia-usuari.md`](docs/guia-usuari.md).
- [ ] Explicar també a l'app i a la fitxa de la botiga (la guia ja ho diu) que a l'iPhone no s'ha de tancar Glycosport des del selector d'apps: iOS no el torna a obrir i el rellotge deixa de rebre glucosa fins que l'usuari l'obre (vist al registre del 5 d'octubre de 2026, de 23:30 a 08:52). El Glance ja avisa amb «Obre Glycosport i comprova cobertura».
- [x] Pàgina web única de Glycosport en català, castellà i anglès: [`web/`](web/) (una pàgina per idioma: `ca.html`, `es.html`, `en.html`), amb vídeo a dalt (espai reservat fins que hi hagi el vídeo; `VIDEO` a `store/tools/make-guide.py`), títol centrat, el rellotge i la sortida d'exemple, i a sota tota la guia.
- [ ] Revisar la guia amb el rellotge i les apps reals, fer pública la pàgina i enllaçar-la des de les botigues i l'app.
- [ ] Substituir la sortida d'exemple de la guia web (`store/tools/make-guide.py`, constants `G`, `E` i `CARBS_AT`) per una sessió real més llarga registrada amb el Data Field, amb anotacions de CH i els paràmetres de l'activitat. L'usuari exportarà el JSON; cal anonimitzar-la (sense hora real, localització ni nom) abans de posar-la a la pàgina.

## Altres rellotges

Estudi inicial (6 d'octubre de 2026, fonts públiques; cal validar-ho amb la documentació de l'SDK i un rellotge real). Detall, contactes i esborranys de correu: [`docs/altres-rellotges.md`](docs/altres-rellotges.md).

- **Suunto — Data Field: probablement viable; Glance: no.** Des de març de 2026 qualsevol desenvolupador pot fer SuuntoPlus Sports Apps (JavaScript, HTML i CSS, extensió SuuntoPlus Editor per a VS Code) i publicar-les a la botiga de Suunto després d'una revisió. Funcionen només amb un mode d'esport actiu (com a màxim 2 per mode): no hi ha equivalent del Glance fora d'activitat. Es poden fer servir amb els botons del rellotge (permetria anotar CH i insulina) i es poden connectar a dispositius Bluetooth LE externs. No consta que puguin parlar amb una app del telèfon ni amb Internet: la via seria que Glycosport fes de sensor BLE amb un servei propi. A Android és factible; a l'iPhone, iOS limita la publicitat BLE en segon pla i cal provar-ho. Rellotges: Suunto 9 Peak Pro, Race, Race 2, Vertical i Vertical 2.
- **COROS — no viable al rellotge avui.** COROS no té cap plataforma d'apps ni de camps de dades de tercers; només una API al núvol per a socis aprovats (activitats després de sincronitzar). Fer passar la glucosa per un sensor estàndard (per exemple, de freqüència cardíaca) falsejaria les dades i no és acceptable. El que sí es pot fer és importar a Glycosport l'activitat de COROS (fitxer FIT o API de socis) i unir-la amb la glucosa a la sessió, sense res al rellotge.

- [ ] Suunto: instal·lar el SuuntoPlus Editor, llegir la documentació de BLE i fer una prova de concepte: Glycosport Android com a perifèric BLE amb glucosa, tendència i antiguitat, i una app SuuntoPlus que ho mostri durant l'activitat.
- [ ] Suunto: provar el mateix amb l'iPhone en segon pla i amb la pantalla bloquejada.
- [ ] Suunto: anotar CH i insulina amb els botons i fer-ho arribar a Glycosport (escriptura BLE al telèfon o fitxer d'activitat via Suunto Cloud API).
- [ ] COROS: valorar la importació d'activitats (FIT o API de socis) per tenir sessions amb glucosa sense app al rellotge, i seguir si COROS obre una plataforma de desenvolupament.
- [ ] Decidir segons les proves i actualitzar la guia, les botigues i `PRODUCT.md`.
- [ ] Escriure a Suunto (partners@suunto.com i Suunto Espanya) i a COROS (api@coros.com) per preguntar per APIs o vies oficials i proposar col·laboració. Contactes i esborranys a [`docs/altres-rellotges.md`](docs/altres-rellotges.md).

## Altres bombes i sensors

Exploració del 7 d'octubre de 2026: [`reports/Altres bombes i sensors.md`](reports/Altres%20bombes%20i%20sensors.md) (notes a `research_notes/`). Conclusió: la glucosa en temps real arriba pel núvol del sensor, no pel de la bomba.

- [x] P0: model de lectura comú (26-10-2026). iPhone: la sincronització llegeix d'una `GlucoseSource` (`ios/App/Glycosport/GlucoseSource.swift`), CareLink Connect és la primera; una font nova n'és una altra implementació. Android: tota font passa per `ReadingRepository.offer`. Les lectures porten sempre l'hora del sensor.
- [ ] Provar Medtronic Simplera i Guardian per CareLink (cal un usuari real).
- [x] P1 a l'iPhone (26-10-2026): LibreLinkUp i Dexcom Share com a fonts (`ios/App/Glycosport/CloudSources.swift`), triades a Ajustos → Font de la glucosa; usuari i contrasenya al Clauer; fallen amb un missatge clar.
- [ ] P1: provar LibreLinkUp i Dexcom Share amb comptes reals (cal un usuari de Libre i un de Dexcom).
- [x] P1 a Android (26-10-2026): les mateixes dues fonts (`source/CloudSources.kt`), llegides quan el rellotge demana la lectura i cada 5 min amb l'app oberta; compte xifrat amb una clau de l'Android Keystore.
- [x] Política de privadesa (26-10-2026): compte de LibreLinkUp o Dexcom Share xifrat al telèfon i enviat només a Abbott o Dexcom.
- [x] Google Play, Seguretat de les dades (fet el 5/11/2026): declarar que l'app envia credencials i salut a Abbott/Dexcom quan es tria aquesta font (xifrat en trànsit, no compartit amb tercers).
- [ ] P2: connector Nightscout, amb IOB des de `devicestatus` (cobreix AndroidAPS, Loop, Trio, xDrip i Juggluco).
- [ ] P3: Android local (`sgv.json` de xDrip+ i Juggluco a 127.0.0.1:17580, AAPS a :28891) i lectura de notificacions d'altres apps (CamAPS FX, Dexcom).
- [x] Botigues: publicar l'app de l'iPhone com a entitat jurídica (App Store 5.1.1(ix); s'envia des de Yogacoop sccl) i mantenir l'avís «no és un dispositiu mèdic; no prendre decisions de tractament amb aquesta pantalla».

## Anàlisi amb IA

- [x] Servidor MCP de Glycosport v0.1 (`tools/glycosport-mcp/`): llegeix l'exportació JSON i dona `llista_sessions`, `resposta_glucosa`, `sessio` i `compara_sessions`. Sense dependències (Python 3.9+), descriptiu, sense recomanacions de dosi.
- [x] v0.2: fitxers FIT de Garmin (FC, temperatura, potència, velocitat, R-R), esforç per sessió (zones, TRIMP, desacoblament, HRV, efecte d'entrenament), `carrega_entrenament` (CTL/ATL/TSB) i `patrons` (glucosa per hora segons glucosa d'inici, intensitat, FC, temperatura, HRV i CH).
- [ ] Provar els FIT amb fitxers reals exportats de Garmin Connect (ara només provat amb FIT fabricats a la prova).
- [x] Dades diàries de Garmin (son, estrès, Body Battery, FC en repòs, estat de l'HRV): per l'API personal, no per l'exportació del compte (vegeu v0.3).
- [ ] Provar-lo a Claude Desktop amb exportacions reals i decidir si es publica.
- [x] API de Garmin Connect, nivell Personal (24-11-2026): `tools/glycosport-mcp/garmin.py` baixa els FIT de les activitats amb la clau personal (clau → token de 24 h → cerca → zip original), sense dependències. La clau es llegeix de `~/.config/garmin/connect-personal-api-key` o `GARMIN_PERSONAL_API_KEY`, com el client oficial de Garmin; mai al xat ni a la configuració de l'MCP. Comprovat: el Data Field no escriu cap camp propi al FIT (no té el permís FitContributor), o sigui que no hi ha glucosa a perdre; la glucosa surt sempre de l'exportació de Glycosport. Fonts: [Personal API](https://developer.garmin.com/gc-developer-program/personal/personal-api/), [Swagger](https://developer.garmin.com/gc-developer-program/personal/swagger-docs/), [client oficial](https://github.com/garmin/connect-personal-api-python).
- [x] Provat amb la clau real (24-11-2026): `python3 garmin.py 30` baixa 6 activitats (ciclisme) a `~/Downloads` i l'MCP les llista com a font «FIT». Els fitxers porten FC, velocitat, distància, altitud, l'efecte d'entrenament i també els missatges propis de Garmin (per exemple el 140, mètriques fisiològiques): semblen l'original sencer, no la versió retallada. No porten intervals R-R (cap missatge 78) ni temperatura al registre.
- [ ] Exportar a mà una d'aquestes activitats i comparar-la amb la de l'API (`python3 garmin.py fitxer.zip`), per confirmar que és el mateix fitxer. Mirar al rellotge si el registre de l'HRV està activat: sense R-R l'MCP no pot donar l'HRV de la sessió.
- [ ] Esborrar a Garmin Connect la clau del 24-11-2026 (es va escriure al xat i a l'historial del terminal) i crear-ne una de nova.
- [x] v0.3 (24-11-2026): amb la clau desada, `server.py` baixa sol les activitats dels últims 30 dies (com a molt un cop per hora, sense fer fallar cap eina si Garmin no respon) i té l'eina `dades_diaries` (son, HRV nocturna, FC en repòs, estrès, Body Battery; fins a 31 dies). Provat amb la clau real.
- [x] Son creuat amb les sessions (24-11-2026): cada sessió porta `nit_abans_garmin` (hores i puntuació de son, HRV nocturna, FC en repòs del dia de la sessió, que és on Garmin arxiva la nit) i `patrons` hi afegeix les correlacions i `per_son_nit_abans` (<6 h, 6–7 h, ≥7 h). Amb l'exportació actual, 9 de 11 sessions amb glucosa tenen son. Garmin talla a 100 peticions seguides (429): una crida per mes de sessions, desada en memòria, i un minut d'espera després d'un error. Corregit de passada: les nits sense son arriben sense data i feien fallar `dades_diaries`.
- [ ] Amb més sessions, mirar si el son explica res: ara són 9, i dues parelles comparteixen nit.
- [x] Registrat a Claude Code (àmbit d'usuari, `GLYCOSPORT_EXPORT=~/Downloads`).
- [x] AthleteData (24-11-2026): descartada la prova de 7 dies. Les seves condicions prohibeixen fer servir el servei per fer un producte competidor, i ara tenim accés oficial a Garmin amb la clau personal. Què val la pena tenir, vist només a les seves pàgines públiques: `replica/recon.md` i `replica/features.csv`. L'inici de sessió no oficial (Taxuspt/garmin_mcp) va donar 429 de Garmin el 2026-10-09; provat i desinstal·lat.
- [x] v0.4 (24-11-2026), del reconeixement: fases del son a `dades_diaries`, eines `vo2max`, `estat_avui` (avui respecte dels propis 30 dies, sense recomanar) i `corba_potencia`, salt de càrrega a `carrega_entrenament`, i totes les eines marcades de només lectura. Provat amb dades reals, tret de la corba de potència: cap FIT actual porta potència, només provada amb fitxers fabricats.
- [x] v0.5 (24-11-2026), de l'informe de paritat: `python3 garmin.py clau` demana la clau en una finestra, la comprova amb Garmin i la desa amb permisos 600; les eines avisen quan l'exportació té la glucosa més vella que les sessions i quan Garmin falla (429, clau rebutjada, sense resposta); `garmin.py` pagina més enllà de 99 activitats i espera el que Garmin diu als 429; `dades_diaries` hi afegeix respiració, passos, minuts d'intensitat i SpO2 de la nit (aquest últim sense comprovar: el rellotge actual no en mesura).
- [x] v0.5.1 (24-11-2026): l'MCP suma totes les exportacions de la carpeta en lloc de llegir només l'última. L'exportació del 24-11 només porta 61 lectures de glucosa d'agost i 213 de setembre (l'app no conserva el detall més enllà d'uns mesos), i en triar-la sola es perdien les 8 sessions d'agost. Sumades: 42 sessions i 22 d'analitzades (10-08 → 19-11). Cada fitxer es llegeix un cop per versió.
- [x] v0.6 (24-11-2026), del que no agrada als usuaris d'un entrenador amb IA (`replica/fixes.md`, 40 missatges de 2 fòrums, mostra petita): eina `estat_dades` (què s'ha llegit i d'on), FC màxima i en repòs llegides de Garmin Connect (176 i 57 en lloc de la més alta registrada i 60; canvia una mica la càrrega i les zones) i les sigles de la càrrega explicades a `carrega_entrenament`. Cap d'aquells missatges parla de glucosa: el que fa Glycosport s'ha de validar amb esportistes amb diabetis (`docs/comunitat.md`).
- [ ] De la comparació amb un MCP de Garmin de codi obert que fa servir la mateixa clau oficial (`replica/parity-garmin-mcp.md`, paritat 61,5): instal·lació d'una ordre o d'un clic sense clonar el repositori; parcials per quilòmetre amb la glucosa de cada tram; cicle menstrual i nutrició de Garmin, que poden moure la glucosa. La resta de dades del cos (pes, hidratació) no cal.
- [x] v0.7 (24-11-2026), de la mateixa comparació: eina `totals` (per mes o setmana: sessions, hores, km, desnivell, càrrega, esports, sessions amb glucosa i amb hipoglucèmia) i eina `tendencies` (mitjanes per mes o setmana del son, l'HRV, la FC en repòs, l'estrès i els passos, fins a 12 mesos, demanant a Garmin per trams de 31 dies i desant-ho en memòria). Provat amb dades reals: 7 mesos en 21 peticions la primera vegada i 3 la segona.
- [x] v0.8 (25-11-2026): eina `metriques_garmin`, que llegeix de l'exportació del compte de Garmin (el `.zip` desat a la carpeta dels FIT) el que la clau personal no dona: preparació per entrenar, recuperació, càrrega aguda i crònica de Garmin, estat d'entrenament, resistència, prediccions de cursa i aclimatació. Provat amb l'exportació real (493 dies, des del 26-12-2024). També noms d'esport de la llista oficial de Garmin (el codi 21 era mal etiquetat). La puntuació de pujada no s'ha pogut comprovar: l'exportació no en porta cap valor.
- [x] v0.8.1 (25-11-2026): cada sessió porta el bloc `garmin_abans` (preparació, recuperació i HRV setmanal d'aquell matí, i càrrega aguda del dia abans) i `patrons` hi creua la glucosa, amb franges per preparació. Amb 23 sessions reals: preparació 0,36, HRV setmanal 0,68, càrrega aguda del dia abans −0,29; no és fiable encara, perquè es barreja amb l'esport, la durada i la glucosa d'inici (senderisme llarg a l'agost, bici curta amb glucosa alta al novembre).
- [x] Panell amb gràfiques (25-11-2026): `python3 panell.py` fa una pàgina HTML local amb les mateixes dades de les eines (dispersió del canvi de glucosa per hora, franges, corbes de les últimes sessions, hores per mes, 90 dies de preparació, son i HRV, i la taula). Sense dependències ni res carregat d'internet; és una foto que cal tornar a generar. Mirat en clar, en fosc i en pantalla estreta.
- [ ] Panell: que es torni a generar sol (ara cal executar l'ordre) i afegir-hi la càrrega (CTL, ATL, TSB).
- [ ] Veure si l'exportació del compte de Garmin es pot demanar sense fer-ho a mà, i tornar a mirar els patrons de la preparació quan hi hagi més sessions del mateix esport i durada.
- [ ] Mirar a les apps per què l'exportació perd la glucosa antiga i si ha de ser així (quants dies es conserven, i si es pot exportar tot l'historial).
- [ ] Glucosa al dia sense exportar a mà: que les apps (iPhone i Android) deixin l'exportació en una carpeta que l'ordinador vegi (per exemple iCloud Drive o Drive) en acabar cada sessió. Ara l'MCP només avisa que l'exportació és vella.
- [ ] Creuar `estat_avui` i el VO2 màx amb la glucosa quan hi hagi més sessions (ara només es poden consultar).

## Publicació oberta

- [x] Connect IQ (29-10-2026): el [Glance](https://apps.garmin.com/apps/add1f749-4db7-46ca-8d2a-78a7886d686a) i el [Data Field](https://apps.garmin.com/apps/1002fcd5-1165-4dee-a6b4-d09109d43e53) publicats.
- [x] Google Play (29-10-2026): [publicada](https://play.google.com/store/apps/details?id=com.katibu.glycosport) a producció, versió 0.1.12 (13). Fitxa amb els textos de la web i captures noves enviades.
- [ ] Google Play 0.1.14 (15), amb les millores d'accessibilitat i R8: paquet fet, falta pujar-lo (notes de la versió a `store/listing/google-play.md`).
- [x] App Store: 0.1.0 (22) [aprovada](https://apps.apple.com/app/id6817328267) el 15-11-2026, després de contestar l'avís automàtic del compte de prova. Enllaç a `STORES["apple"]` i web regenerada.
- [x] App Store 0.1.1, amb les millores d'accessibilitat i el disseny de l'iPhone Duo: ja aprovada (App Store Connect ho diu en rebutjar una build nova de la 0.1.1 el 26-11-2026).
- [ ] App Store 0.1.2 (25), amb l'avís de rellotge de bomba avançat (demana permís de notificacions) i la reparació de les lectures de sessió desades dues hores tard: provar-la per TestFlight amb la bomba abans d'enviar-la a revisió. Crear la versió 0.1.2, triar-hi la build 25 i posar-hi les novetats de `store/listing/app-store.md` (i les captures del Duo amb `store/tools/ios-screenshots/upload.py`, si no es van pujar amb la 0.1.1).
- [x] Pàgina preparada per a la publicació oberta: botons de descàrrega (App Store, Google Play, Connect IQ), passos d'instal·lació des de les botigues, enllaços directes a la guia, compatibles i problemes.
- [x] Enllaços de les tres botigues a `STORES` de `store/tools/make-guide.py` (Connect IQ i Google Play el 29-10-2026, App Store el 15-11-2026) i guia regenerada.
- [ ] Bústia de suggeriments: decidir l'adreça o el formulari i posar-la a la guia, a l'app (Ajustos) i a les fitxes de les botigues.
