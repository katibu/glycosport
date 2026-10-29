#!/bin/sh
# capture.sh <lang> <outdir>: fresh app data, the demo sessions named in <lang>, five screens.
# Called by make.sh, which sets ADB and T (temp dir holding glycosport-demo.json).
set -e
HERE=$(dirname "$0"); L=$1; OUT=$2; APP=com.katibu.glycosport
case $L in
  ca) A="Tirada llarga a Collserola"; B="Cursa"; CH="Relació exercici"; DAY="darreres 24 h"; SES="Sessions"; SET="Ajustos" ;;
  es) A="Tirada larga en Collserola"; B="Carrera"; CH="Relación ejercicio"; DAY="últimas 24 h"; SES="Sesiones"; SET="Ajustes" ;;
  en) A="Long run in Collserola"; B="Run"; CH="Exercise–glucose"; DAY="last 24 h"; SES="Sessions"; SET="Settings" ;;
esac

# Fresh demo readings (the last one a minute old) and the app language, then launch with the demo watch.
start() {
  $ADB shell am force-stop $APP
  python3 "$HERE/seed_readings.py" "$T/readings.xml"
  printf "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n    <string name=\"app.language\">%s</string>\n</map>\n" "$L" > "$T/settings.xml"
  for f in readings settings; do
    $ADB push "$T/$f.xml" /data/local/tmp/$f.xml >/dev/null && $ADB shell chmod 644 /data/local/tmp/$f.xml
    $ADB shell run-as $APP cp /data/local/tmp/$f.xml shared_prefs/$f.xml
  done
  $ADB shell am start -n $APP/.ui.MainActivity --ez demoConnected true >/dev/null
  $ADB shell sleep 3
}

# Clean status bar: the current time, full battery and wifi, no notification icons.
statusbar() {
  $ADB shell settings put global sysui_demo_allowed 1
  for c in "enter" "clock -e hhmm $(date +%H%M)" "battery -e level 100 -e plugged false" \
           "network -e wifi show -e level 4 -e fully true" "network -e mobile hide" "notifications -e visible false"; do
    $ADB shell am broadcast -a com.android.systemui.demo -e command $c >/dev/null
  done
}

shot() { $ADB exec-out screencap -p > "$OUT/$L-$1.png"; }

python3 -c "import json,sys; d=open(sys.argv[1]).read(); d=d.replace('\"Tirada llarga a Collserola\"', json.dumps(sys.argv[2])).replace('\"Cursa\"', json.dumps(sys.argv[3])); open(sys.argv[4],'w').write(d)" \
  "$T/glycosport-demo.json" "$A" "$B" "$T/glycosport-demo-$L.json"
$ADB push "$T/glycosport-demo-$L.json" /sdcard/Download/ >/dev/null
$ADB shell pm clear $APP >/dev/null
$ADB shell cmd notification allow_listener $APP/$APP.source.MiniMedNotificationListener
$ADB shell pm grant $APP android.permission.POST_NOTIFICATIONS
$ADB shell am start -n $APP/.ui.MainActivity --ez demoConnected true >/dev/null
$ADB shell sleep 4; $ADB shell run-as $APP mkdir -p shared_prefs
start
python3 "$HERE/tap.py" "$SET"; $ADB shell sleep 1
python3 "$HERE/tap.py" "(JSON)" --scroll; $ADB shell sleep 2
python3 "$HERE/tap.py" "glycosport-demo-$L"; $ADB shell sleep 2
python3 "$HERE/tap.py" "OK"

start; statusbar; $ADB shell sleep 1
shot 1-now
python3 "$HERE/scroll_to.py" "$DAY" 480; $ADB shell sleep 1; shot 2-chart
python3 "$HERE/tap.py" "$SES"; $ADB shell sleep 1; shot 3-sessions
$ADB shell input tap 540 990; $ADB shell sleep 2   # the first session
python3 "$HERE/scroll_to.py" "$CH" 630; $ADB shell sleep 1; shot 4-session
python3 "$HERE/tap.py" "$SET"; $ADB shell sleep 1
for i in 1 2 3; do $ADB shell input swipe 540 500 540 1600 300; done; $ADB shell sleep 1
$ADB shell input tap 800 410; $ADB shell sleep 1; shot 5-sources   # the glucose source picker, open
$ADB shell input keyevent BACK
