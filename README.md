# Glycosport

Aplicació local i experimental per consultar glucosa a l'iPhone i al Garmin,
relacionar-la amb l'activitat esportiva i conservar sessions per analitzar-les.
El desenvolupament actual funciona amb CareLink, iPhone i Garmin Enduro 3.

> Aquest projecte és només informatiu i de lectura. No administra insulina, no modifica la bomba, no calcula dosis, no substitueix les alarmes oficials i no s'ha d'utilitzar com a única base per prendre decisions terapèutiques.

## Estat actual

Hi ha una aplicació iOS, un Glance i un Data Field Connect IQ. El canal físic
iPhone–Garmin, les lectures CareLink, les sessions, les gràfiques i les
exportacions s'han validat iterativament. Consulta
[`docs/architecture.md`](docs/architecture.md) per a l'arquitectura i
[`PLAN.md`](PLAN.md) per al full de ruta.

## Components

- `ios/`: aplicació iPhone, CareLink, sessions, anàlisi i exportacions.
- `garmin/`: Data Field d'activitat, glucosa i telemetria esportiva.
- `garmin-glance/`: consulta ràpida i pantalles detallades al rellotge.
- `docs/`: arquitectura, decisions, seguretat i estat del producte.

## Estructura

- `ios/`: nucli Swift provable i aplicació iOS.
- `garmin/`: Data Field Connect IQ per a l'Enduro 3.
- `garmin-glance/`: Glance Connect IQ per a l'Enduro 3.
- `fixtures/anonymized/`: dades exclusivament fictícies.
- `docs/`: arquitectura, contracte, riscos i decisions.
- `tools/`: eines locals futures; cap eina envia dades a Internet.

## Preparació local

L'entorn local ja usa Xcode 26.6, Connect IQ SDK 9.2.0, el SDK de l'Enduro 3 i Garmin Companion App SDK d'iOS 1.8.0. Abans d'executar al telèfon, cal seleccionar l'Apple Developer Team a Signing & Capabilities.

El model Swift es pot provar, si hi ha una toolchain Swift funcional, amb:

```sh
cd ios
swift run BridgeCoreChecks
```

No afegeixis credencials, tokens, identificadors de pacient ni respostes
completes de CareLink al repositori.

## Documents de referència originals

Els fitxers `Projecte_MiniMed_780G_iPhone_Garmin_Enduro3.docx`, `PROJECT.webarchive` (arxiu web de Safari) i el PDF original es conserven sense modificacions a l'arrel.
