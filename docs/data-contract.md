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

Tendències permeses: `doubleUp`, `up`, `upRight`, `flat`, `downRight`, `down`, `doubleDown`, `unknown`.

## Frescor

Una sola regla per a tot el projecte, definida a `ios/Sources/BridgeCore/Freshness.swift`
i copiada a `garmin/source/Freshness.mc` i `garmin-glance/source/Freshness.mc`
(cal canviar-les juntes). Són llindars informatius de visualització, no recomanacions mèdiques.

| Antiguitat de `ts` | Estat | Com es mostra |
|---|---|---|
| fins a 10 min | recent | valor normal |
| de 10 a 15 min | retardada | valor amb avís |
| més de 15 min | obsoleta | no es mostra com a valor actual i no s'envia al Garmin |
| més de 2 min en el futur | invàlida | es rebutja: mai es presenta com a lectura actual |

L'iPhone també rebutja una lectura més nova que la darrera pujada que CareLink
té registrada (`lastMedicalDeviceDataUpdateServerTime`), perquè indica una hora
mal interpretada (per exemple, hora local de la bomba llegida com a UTC).
