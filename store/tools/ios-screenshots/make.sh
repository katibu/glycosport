#!/bin/zsh
# App Store screenshots: five 1284x2778 screens (the 6.5" size App Store Connect asks for) per language (ca, es, en) into
# store/listing/iphone, taken on the simulator by the GlycosportScreenshots UI test with demo data.
# Usage: store/tools/ios-screenshots/make.sh   (needs Xcode, XcodeGen and an "iPhone 17 Pro Max" simulator)
#        store/tools/ios-screenshots/make.sh duo   the iPhone Duo's outer display, 1398x2034, into store/listing/iphone-duo
set -e
cd "$(dirname "$0")/../../.."
DEVICE="iPhone 17 Pro Max"; OUT=$PWD/store/listing/iphone
# On the Duo the accessibility audit samples the dark inner display and fails every element, so only the screenshots run.
ONLY=()
[[ $1 == duo ]] && DEVICE="iPhone Duo" && OUT=$PWD/store/listing/iphone-duo && ONLY=(-only-testing:GlycosportScreenshots/ScreenshotTests)
mkdir -p $OUT
T=$(mktemp -d)
SIM=$(xcrun simctl list devices available | sed -n "s/^ *$DEVICE (\([0-9A-F-]*\)).*/\1/p" | head -1)
xcrun simctl boot $SIM 2>/dev/null || true
xcrun simctl bootstatus $SIM -b >/dev/null
xcrun simctl status_bar $SIM override --time "$(date +%H:%M)" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4

cd ios
xcodegen generate -q
xcodebuild build-for-testing -project Glycosport.xcodeproj -scheme Screenshots -destination "id=$SIM" -derivedDataPath build/screenshots -quiet
APP=build/screenshots/Build/Products/Debug-iphonesimulator/Glycosport.app

python3 ../store/tools/make-demo-export.py $T/glycosport-demo.json
for L in ca es en; do
  case $L in
    ca) A="Tirada llarga a Collserola"; B="Cursa" ;;
    es) A="Tirada larga en Collserola"; B="Carrera" ;;
    en) A="Long run in Collserola"; B="Run" ;;
  esac
  # Fresh app data for each language, with the demo sessions named in it.
  xcrun simctl uninstall $SIM com.katibu.glycosport
  xcrun simctl install $SIM $APP
  D=$(xcrun simctl get_app_container $SIM com.katibu.glycosport data)
  mkdir -p "$D/Documents"
  python3 -c "import json,sys; d=open(sys.argv[1]).read(); d=d.replace('\"Tirada llarga a Collserola\"', json.dumps(sys.argv[2])).replace('\"Cursa\"', json.dumps(sys.argv[3])); open(sys.argv[4],'w').write(d)" \
    $T/glycosport-demo.json "$A" "$B" "$D/Documents/glycosport-demo.json"
  TEST_RUNNER_GLYCO_LANG=$L TEST_RUNNER_GLYCO_OUT=$OUT xcodebuild test-without-building -project Glycosport.xcodeproj -scheme Screenshots \
    -destination "id=$SIM" -derivedDataPath build/screenshots -quiet $ONLY
done

xcrun simctl status_bar $SIM clear
[[ $1 == duo ]] && echo "Screenshots in store/listing/iphone-duo" && exit
# The 6.9" simulator gives 1320x2868; App Store Connect wants 1284x2778: scale to 1284 wide, trim 12 px at the bottom.
for f in $OUT/*.png; do sips --resampleWidth 1284 $f >/dev/null && sips -c 2778 1284 --cropOffset 0 0 $f >/dev/null; done
echo "Screenshots in store/listing/iphone: {ca,es,en}-{1-now,2-chart,3-sessions,4-session,5-sources}.png"
