# ADR-007 — Font d'HRV i dependències mòbils

## Estat

Acceptada provisionalment el 3 de setembre de 2026.

## Context

Les sessions necessiten HRV de la nit anterior i HRV inicial, final i mitjana.
L'usuari no sincronitza Garmin amb Apple Health i vol reduir el nombre
d'aplicacions actives i el consum de bateria.

## Decisió

- No fer Apple Health obligatori.
- Calcular RMSSD durant l'activitat directament a l'Enduro 3 a partir dels
  intervals RR oficialment exposats per Connect IQ.
- Activar la captura només mentre el Data Field és visible.
- Preparar el model per a HRV nocturna, però deixar-la absent fins a integrar la
  Garmin Connect Health API oficial.
- Sol·licitar el Garmin Connect Developer Program abans d'intentar recuperar
  dades històriques del núvol.
- No usar endpoints privats de Garmin Connect.

## Conseqüències

- Les activitats noves poden tenir HRV inicial, final i mitjana sense HealthKit.
- La disponibilitat i qualitat depenen dels intervals RR lliurats pel sensor.
- Les sessions antigues no es poden completar automàticament fins a tenir una
  font oficial d'historial.
- La nit anterior continuarà com a “No disponible” de manera explícita.
- Es redueixen dependències, però la captura d'intervals pot tenir un petit cost
  energètic només durant l'activitat.
