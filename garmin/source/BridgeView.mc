using Toybox.Application.Storage;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.WatchUi;

class BridgeView extends WatchUi.View {
    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_LARGE, "--", Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(dc.getWidth() / 2, (dc.getHeight() / 2) + 45, Graphics.FONT_SMALL, "SENSE DADES", Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }

        var glucose = reading["sg"];
        var timestamp = reading["ts"];
        var trend = trendText(reading["trend"]);
        var age = Time.now().value() - timestamp;
        var ageMinutes = age / 60;
        var state = age > 600 ? "DADA ANTIGA" : trend;
        dc.drawText(dc.getWidth() / 2, 65, Graphics.FONT_XTINY, "GLUCOSA", Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2 - 45, Graphics.FONT_NUMBER_THAI_HOT, glucose.toString(), Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2 + 45, Graphics.FONT_MEDIUM, state, Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() - 70, Graphics.FONT_SMALL, "fa " + ageMinutes.toString() + " min", Graphics.TEXT_JUSTIFY_CENTER);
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
