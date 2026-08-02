# GarminMedtronicBridge

Prototip local i experimental per mostrar al Garmin Enduro 3 una lectura de glucosa rebuda des d'una app d'iPhone. El primer objectiu és validar el canal iPhone ↔ Garmin amb dades **fictícies**; la integració amb CareLink queda fora d'aquesta primera prova.

> Aquest projecte és només informatiu i de lectura. No administra insulina, no modifica la bomba, no calcula dosis, no substitueix les alarmes oficials i no s'ha d'utilitzar com a única base per prendre decisions terapèutiques.

## Estat

Versió inicial `0.1.0`: app iOS compilable, Garmin Companion SDK 1.8.0 integrat i Data Field compilable per a Enduro 3. El canal complet encara s'ha de verificar en dispositius físics.

## Primer PoC

1. L'iPhone crea una lectura fictícia.
2. L'app companion l'envia mitjançant el Garmin Connect IQ Companion App SDK.
3. El Data Field la desa i mostra valor, tendència i antiguitat.
4. El rellotge marca explícitament qualsevol lectura antiga.

## Estructura

- `ios/`: nucli Swift provable i punt d'entrada per a la futura app iOS.
- `garmin/`: esquelet Connect IQ en Monkey C per a l'Enduro 3.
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

No s'ha inicialitzat cap repositori Git. No afegeixis credencials, tokens, identificadors de pacient ni respostes completes de CareLink al projecte.

## Documents de referència originals

Els fitxers `Projecte_MiniMed_780G_iPhone_Garmin_Enduro3.docx`, `PROJECT.md` i el PDF original es conserven sense modificacions a l'arrel.
