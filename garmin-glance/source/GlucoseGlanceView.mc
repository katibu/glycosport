using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.WatchUi;

(:glance)
class GlucoseGlanceView extends WatchUi.GlanceView {
    function initialize() { GlanceView.initialize(); }

    function onReadingReceived() as Void {
        WatchUi.requestUpdate();
    }

    function onShow() as Void {
        Communications.transmit({ "v" => 1, "cmd" => "refresh" }, null, new RefreshConnectionListener());
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        GlanceView.onUpdate(dc);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_GLANCE, "--  ACTUALITZANT", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var ageMinutes = (Time.now().value() - reading["ts"]) / 60;
        var suffix = ageMinutes > 10 ? "ANTIGA" : trendText(reading["trend"]);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_GLANCE, reading["sg"].toString() + "  " + suffix + "  " + ageMinutes.toString() + "m", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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
