using Toybox.Application.Storage;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.WatchUi;

(:glance)
class BridgeGlanceView extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(8, dc.getHeight() / 2, Graphics.FONT_SMALL, "Glucosa  --  SENSE DADES", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var glucose = reading["sg"];
        var timestamp = reading["ts"];
        var ageMinutes = (Time.now().value() - timestamp) / 60;
        var suffix = ageMinutes > 10 ? "  ANTIGA" : "  " + trendText(reading["trend"]);
        dc.drawText(8, dc.getHeight() / 2, Graphics.FONT_MEDIUM, glucose.toString() + suffix + "  " + ageMinutes.toString() + "m", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function trendText(trend) {
        if (trend == null) { return "?"; }
        if (trend.equals("doubleUp")) { return "UP++"; }
        if (trend.equals("up")) { return "UP"; }
        if (trend.equals("upRight")) { return "UP+"; }
        if (trend.equals("flat")) { return "FLAT"; }
        if (trend.equals("downRight")) { return "DOWN-"; }
        if (trend.equals("down")) { return "DOWN"; }
        if (trend.equals("doubleDown")) { return "DOWN--"; }
        return "?";
    }
}
