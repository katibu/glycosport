using Toybox.Graphics;
using Toybox.Lang;

// Mirrors GlucoseRange (iOS) and GlucoseLevel (Android): white in range,
// dark orange above it up to 250 mg/dL, raspberry below range or above 250.
// The phone sends the user's range as "rl"/"rh" (mg/dL); 70-180 otherwise.
// Colours sit on the MIP 64-colour palette so they render exactly.
(:glance)
module GlucoseColor {
    const CRITICAL_HIGH = 250;
    const HIGH = 0xFF5500;
    const CRITICAL = 0xFF0055;

    function forReading(reading) as Lang.Number {
        var glucose = reading["sg"];
        if (!(glucose instanceof Lang.Number)) { return Graphics.COLOR_WHITE; }
        var low = reading["rl"] instanceof Lang.Number ? reading["rl"] : 70;
        var high = reading["rh"] instanceof Lang.Number ? reading["rh"] : 180;
        if (glucose < low || glucose > CRITICAL_HIGH) { return CRITICAL; }
        if (glucose > high) { return HIGH; }
        return Graphics.COLOR_WHITE;
    }
}
