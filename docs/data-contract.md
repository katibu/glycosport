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
| `sg` | enter | sí | Glucosa; mai s'utilitza `0` per representar absència |
| `unit` | text | sí | `mgdl` o `mmol` |
| `trend` | text | sí | Tendència normalitzada |
| `ts` | enter | sí | Timestamp Unix de la font |
| `received` | enter | sí | Timestamp Unix de recepció a l'iPhone |
| `status` | text | sí | `ok`, `delayed`, `authError` o `unavailable` |

Tendències permeses: `doubleUp`, `up`, `upRight`, `flat`, `downRight`, `down`, `doubleDown`, `unknown`.

Els llindars de frescor són configuració informativa, no recomanacions mèdiques. El valor inicial de desenvolupament és: recent fins a 7 minuts, retardada entre 8 i 15 minuts, obsoleta per sobre de 15 minuts.

