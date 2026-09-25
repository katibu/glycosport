# Glycosport per a Android

Font local de glucosa sense Internet (ADR-008): llegeix la notificació de
MiniMed Mobile al mateix telèfon i envia la lectura al Glance i al Data Field
de l'Enduro 3 per Bluetooth, amb el mateix missatge i les mateixes regles de
frescor que l'iPhone.

Pestanyes com a l'iPhone: **Ara**, **Sessions** (activitats del Data Field
Glyco amb glucosa, CH i insulina, corbes, comparatives i exportació) i
**Ajustos**.

Estat: prova de concepte. Encara no s'ha vist cap notificació real de MiniMed
Mobile; la pantalla **Font** registra cada notificació i el motiu pel qual s'ha
acceptat o rebutjat, i «Compartir forma» envia el text amb les xifres ocultes.

## Compilar

```sh
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
./gradlew testDebugUnitTest assembleDebug
```

L'APK de depuració queda a `app/build/outputs/apk/debug/app-debug.apk`. La
versió de depuració inclou, a Ajustos → Font de dades, una notificació de prova
i una sessió de prova per provar-ho a l'emulador, on MiniMed Mobile i el Garmin
no funcionen.
