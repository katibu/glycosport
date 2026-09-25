# ADR-008 — Android: font local de glucosa amb el model xDrip+

## Estat

Proposada el 25 de setembre de 2026. Pendent de validar amb un telèfon Android
real amb MiniMed Mobile connectat a la bomba.

## Context

- Sense cobertura no arriben dades: MiniMed Mobile no pot pujar a CareLink i
  Glycosport no les pot descarregar. A iOS no hi ha cap via local: una app no
  pot llegir les dades ni les notificacions d'una altra app, i MiniMed Mobile no
  escriu glucosa a Apple Salut (verificat a l'iPhone de l'usuari).
- A Android, xDrip+ i GlucoDataHandler llegeixen en local la notificació de les
  apps de CGM i publiquen la lectura sense Internet. xDrip+ també exposa un
  servei web local compatible amb l'API de Nightscout, que fan servir moltes
  esferes de Garmin.
- Nightscout pròpiament dit és un servidor a Internet alimentat des de CareLink:
  continua necessitant cobertura, un servidor mantingut i les credencials de
  CareLink fora del telèfon. No resol el cas sense cobertura.
- La bomba 780G només accepta un telèfon: el telèfon Android ha de ser el que
  té MiniMed Mobile.

## Decisió

Glycosport Android seguirà el model local de xDrip+:

```text
MiniMed 780G → (BLE) → MiniMed Mobile (Android)
                          ↓ notificació
                  Glycosport Android
                          ↓ Connect IQ Mobile SDK per a Android (BLE)
                  Enduro 3: Glance i Data Field actuals
```

1. **Font principal:** `NotificationListenerService` propi que llegeix la
   notificació de MiniMed Mobile. Funciona sense Internet i sense cap app
   intermediària.
2. **Font alternativa:** si l'usuari ja fa servir xDrip+, acceptar les lectures
   que xDrip+ difon localment al telèfon, com a font seleccionable. Glycosport
   no depèn de xDrip+ per funcionar.
3. **CareLink com a font de reserva:** amb cobertura, el mateix client CareLink
   (CareLink Connect amb refresh token) completa l'historial i les dades de
   bomba que la notificació no porta.
4. **Contracte amb el Garmin sense canvis:** mateix missatge, mateix
   `FreshnessPolicy` (recent ≤ 10 min, obsoleta > 15 min) i mateixes regles
   d'hora futura. El rellotge no sap si la dada ve d'Android o d'iPhone.
5. **No s'implementa cap servidor** ni servei web local propi en aquesta fase.

## Regles de seguretat de la font

- Una notificació sense valor numèric vàlid o amb glucosa 0 no és una lectura.
- Si la notificació no porta l'hora de la lectura, es fa servir l'hora de
  publicació de la notificació, mai l'hora de lectura del telèfon; una
  notificació que no canvia no rejoveneix la lectura.
- Si MiniMed Mobile deixa de publicar, la lectura envelleix i passa a obsoleta
  com ara.
- Només lectura: cap acció sobre la notificació ni sobre MiniMed Mobile.

## Validació prèvia (prova de concepte)

Abans de construir l'app completa, una app mínima que només mostri el que
llegeix ha de respondre:

1. La notificació de MiniMed Mobile a Android conté glucosa i tendència?
2. Porta l'hora de la lectura o només la de publicació?
3. El contingut es pot llegir amb la pantalla bloquejada i en segon pla, i
   sobreviu a l'estalvi de bateria del fabricant del telèfon?
4. Quantes lectures es perden en una prova d'activitat de dues hores?

Si la notificació no conté la glucosa, aquesta decisió es revisa i la via local
queda descartada per a Android, igual que a iOS.

## Conseqüències

- Primera via sense cobertura del projecte, però només a Android i amb
  MiniMed Mobile en aquell telèfon.
- La lectura depèn del format de la notificació de Medtronic: un canvi d'idioma,
  de format o de versió la pot trencar. Cal un parser amb proves i errors
  explícits, com el de CareLink.
- Cal gestionar el permís d'accés a notificacions i les exclusions d'estalvi de
  bateria.
- xDrip+ (GPL-3.0) es fa servir com a referència de comportament i com a font
  opcional per missatges locals; no se n'incorpora codi.
- La lògica compartida (model de lectura, frescor, contracte Garmin) s'ha de
  mantenir idèntica a iOS i Android.
