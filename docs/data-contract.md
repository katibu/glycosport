# Contracte de dades iPhone ↔ Garmin

Versió inicial: `1`.

```json
{
  "v": 1,
  "sg": 112,
  "unit": "mgdl",
  "trend": "downRight",
  "ts": 1785349200,
  "received": 1785349320,
  "status": "ok"
}
```

## Camps

| Camp | Tipus | Obligatori | Significat |
|---|---|---:|---|
| `v` | enter | sí | Versió del contracte |
| `sg` | enter | sí | Glucosa, **sempre en mg/dL**; mai s'utilitza `0` per representar absència |
| `unit` | text | sí | Unitat de visualització preferida: `mgdl` o `mmol`. Si és `mmol`, es mostra `sg / 18.016` amb un decimal |
| `trend` | text | sí | Tendència normalitzada |
| `ts` | enter | sí | Timestamp Unix de la font |
| `received` | enter | sí | Timestamp Unix de recepció a l'iPhone |
| `status` | text | sí | `ok`, `delayed`, `authError` o `unavailable` |
| `rl`, `rh` | enter | no | Franja objectiu de l'usuari en mg/dL (per defecte 70 i 180) |

Tendències permeses: `doubleUp`, `up`, `upRight`, `flat`, `downRight`, `down`, `doubleDown`, `unknown`.

## Color de la lectura

Mateixa regla a l'iPhone (`GlucoseRange`), Android (`GlucoseLevel`) i Garmin (`GlucoseColor.mc`):

| Glucosa (mg/dL) | Color |
|---|---|
| dins de `rl`–`rh` | blanc |
| per sobre de `rh`, fins a 250 | taronja fosc (`#E06619`; `#FF5500` al Garmin) |
| per sota de `rl` o per sobre de 250 | vermell gerd (`#E30B5C`; `#FF0055` al Garmin) |

Una lectura antiga es continua mostrant en gris i sense aquest color.

## Frescor

Una sola regla per a tot el projecte, definida a `ios/Sources/BridgeCore/Freshness.swift`
i copiada a `garmin-shared/Freshness.mc`, que comparteixen el Data Field i el Glance
(cal canviar-les juntes: Swift, Kotlin i Monkey C). Són llindars informatius de visualització, no recomanacions mèdiques.

| Antiguitat de `ts` | Estat | Com es mostra |
|---|---|---|
| fins a 10 min | recent | valor normal |
| de 10 a 15 min | retardada | valor amb avís |
| més de 15 min | obsoleta | no es mostra com a valor actual i no s'envia al Garmin |
| més de 2 min en el futur | invàlida | es rebutja: mai es presenta com a lectura actual |

L'iPhone també rebutja una lectura més nova que la darrera pujada que CareLink
té registrada (`lastMedicalDeviceDataUpdateServerTime`), perquè indica una hora
mal interpretada (per exemple, hora local de la bomba llegida com a UTC).

## Hores de CareLink

- Els camps de text de la bomba (`lastSG.datetime`, `sgs[].datetime`) porten
  l'hora de rellotge de la bomba amb un sufix UTC fals. Verificat amb una
  resposta real a l'estiu: +7107 s respecte a l'iPhone i +7149 s respecte a la
  pujada (UTC+2). Es llegeixen com a hora local amb el fus horari de l'iPhone.
- Els camps `…ServerTime` els posa CareLink en UTC real i es llegeixen tal qual.
- Si Medtronic arreglés el sufix, les lectures semblarien més antigues, mai més
  recents, i els controls d'hora futura continuen actius.
