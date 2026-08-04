using Toybox.Application.Storage;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.WatchUi;

(:glance)
class GlucoseGlanceView extends WatchUi.GlanceView {
    function initialize() { GlanceView.initialize(); }

    function onReadingReceived() as Void {
        WatchUi.requestUpdate();
    }

    // A glance must render immediately from its local cache. Starting a phone
    // transmission here can abort or delay the glance lifecycle on the Enduro 3.
    function onShow() as Void {}

    function onUpdate(dc as Graphics.Dc) as Void {
        GlanceView.onUpdate(dc);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_GLANCE, "--  ACTUALITZANT", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var ageMinutes = (Time.now().value() - reading["ts"]) / 60;
        var valueY = dc.getHeight() * 0.29;
        var ageY = dc.getHeight() * 0.82;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() * 0.43, valueY, Graphics.FONT_LARGE, reading["sg"].toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        drawTrendArrow(dc, reading["trend"], dc.getWidth() * 0.72, valueY, 18);

        dc.setColor(ageMinutes > 10 ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() * 0.54, ageY, Graphics.FONT_GLANCE, "actualitzat fa " + ageMinutes.toString() + " min", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawTrendArrow(dc as Graphics.Dc, trend, x, y, size) as Void {
        var direction = 0;
        if (trend != null) {
            if (trend.equals("doubleUp") || trend.equals("up") || trend.equals("upRight")) { direction = -1; }
            if (trend.equals("doubleDown") || trend.equals("down") || trend.equals("downRight")) { direction = 1; }
        }

        dc.setPenWidth(5);
        if (direction == 0) {
            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(x - size, y, x + size, y);
            dc.drawLine(x + size, y, x + size - 9, y - 8);
            dc.drawLine(x + size, y, x + size - 9, y + 8);
        } else {
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            var endY = y + (direction * size);
            dc.drawLine(x, y - (direction * size), x, endY);
            dc.drawLine(x, endY, x - 8, endY - (direction * 9));
            dc.drawLine(x, endY, x + 8, endY - (direction * 9));
        }
        dc.setPenWidth(1);
    }
}
