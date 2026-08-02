# Arquitectura

## MVP previst

```text
MiniMed 780G → MiniMed Mobile → CareLink Cloud
                                      ↓
                              app iPhone (Swift)
                                      ↓
                         Garmin Companion App SDK
                                      ↓
                         Enduro 3 (Glance/Data Field)
```

El PoC inicial substitueix CareLink per una font de dades fictícia. Això aïlla el risc de comunicació iPhone ↔ Garmin abans d'afegir autenticació o dades de salut.

## Capes

- Presentació: UI iPhone i Data Field/Glance Garmin.
- Casos d'ús: obtenir, validar, desar i enviar l'última lectura.
- Domini: `GlucoseReading`, tendència, unitat i estat.
- Infraestructura: futur client CareLink, Keychain i Garmin Mobile SDK.

## Regles invariants

- Només lectura; no hi ha cap camí d'escriptura a la bomba.
- `sourceTimestamp` és obligatori.
- Un valor absent no es converteix mai en zero.
- El Garmin calcula localment l'antiguitat.
- Les credencials no surten de l'iPhone.

