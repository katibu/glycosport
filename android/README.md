# Glycosport per a Android

Font local de glucosa sense Internet (ADR-008): llegeix la notificació de
MiniMed Mobile al mateix telèfon i envia la lectura al Glance i al Data Field
de l'Enduro 3 per Bluetooth, amb el mateix missatge i les mateixes regles de
frescor que l'iPhone.

Estat: prova de concepte. Encara no s'ha vist cap notificació real de MiniMed
Mobile; la pantalla **Font** registra cada notificació i el motiu pel qual s'ha
acceptat o rebutjat, i «Compartir forma» envia el text amb les xifres ocultes.

## Compilar

```sh
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
./gradlew testDebugUnitTest assembleDebug
```

L'APK de depuració queda a `app/build/outputs/apk/debug/app-debug.apk`. La
versió de depuració inclou una notificació de prova per provar el circuit a
l'emulador, on MiniMed Mobile no funciona.
