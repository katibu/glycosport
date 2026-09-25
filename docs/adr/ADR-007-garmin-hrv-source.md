# ADR-007 — Font d'HRV i dependències mòbils

## Estat

Esmenada el 4 de setembre de 2026 després de validar-la a l'Enduro 3.

## Context

Les sessions necessiten HRV de la nit anterior i HRV inicial, final i mitjana.
L'usuari no sincronitza Garmin amb Apple Health i vol reduir el nombre
d'aplicacions actives i el consum de bateria.

## Decisió

- No fer Apple Health obligatori.
- No calcular RMSSD directament des del Data Field: l'Enduro 3 denega
  `registerSensorDataListener` a aquest tipus d'aplicació i provoca un error
  `IQ!` abans de dibuixar la glucosa.
- Mantenir preparats els camps HRV sense inventar valors absents.
- Preparar el model per a HRV nocturna, però deixar-la absent fins a integrar la
  Garmin Connect Health API oficial.
- Sol·licitar el Garmin Connect Developer Program abans d'intentar recuperar
  dades històriques del núvol.
- No usar endpoints privats de Garmin Connect.

## Conseqüències

- La lectura de glucosa torna a ser independent i no pot fallar per l'accés HRV.
- L'HRV inicial, final, mitjana i nocturna requereix una font oficial compatible.
- Les sessions antigues no es poden completar automàticament fins a tenir una
  font oficial d'historial.
- La nit anterior continuarà com a “No disponible” de manera explícita.
- No s'afegeix consum de bateria per mostreig directe de sensors des del Data
  Field.
