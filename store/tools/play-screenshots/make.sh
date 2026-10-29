#!/bin/zsh
# Google Play screenshots: five 1080x1920 screens per language (ca, es, en) into store/listing,
# taken on the Android emulator from a debug build with demo data (nothing real).
# Usage: store/tools/play-screenshots/make.sh   (needs the AVD "glycosport", Java 17 and the Android SDK)
set -e
cd "$(dirname "$0")/../../.."
HERE=store/tools/play-screenshots
SDK=${ANDROID_HOME:-$(sed -n 's/^sdk.dir=//p' android/local.properties)}
export ADB=$SDK/platform-tools/adb
export JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home}
export T=$(mktemp -d)

# Capture build: the two debug-only rows in Settings are hidden, then the source goes back as it was.
SETTINGS=android/app/src/main/java/com/katibu/glycosport/ui/SettingsScreen.kt
grep -q '                        if (BuildConfig.DEBUG) {' $SETTINGS
trap "sed -i '' 's/if (false \&\& BuildConfig.DEBUG) {/if (BuildConfig.DEBUG) {/' $SETTINGS" EXIT
sed -i '' 's/                        if (BuildConfig.DEBUG) {/                        if (false \&\& BuildConfig.DEBUG) {/' $SETTINGS
(cd android && ./gradlew -q assembleDebug)
sed -i '' 's/if (false \&\& BuildConfig.DEBUG) {/if (BuildConfig.DEBUG) {/' $SETTINGS

if ! $ADB get-state >/dev/null 2>&1; then
  $SDK/emulator/emulator -avd glycosport -no-snapshot-save -no-audio -no-boot-anim >$T/emulator.log 2>&1 &
fi
$ADB wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'
$ADB install -r android/app/build/outputs/apk/debug/app-debug.apk >/dev/null
$ADB shell wm size 1080x1920

python3 store/tools/make-demo-export.py $T/glycosport-demo.json
for L in ca es en; do $HERE/capture.sh $L store/listing; done

$ADB shell wm size reset
$ADB shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null
echo "Screenshots in store/listing: {ca,es,en}-{1-now,2-chart,3-sessions,4-session,5-sources}.png"
