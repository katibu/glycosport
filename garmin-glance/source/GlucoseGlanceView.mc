using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Time;
using Toybox.WatchUi;

(:glance)
class GlucoseGlanceView extends WatchUi.GlanceView {
    function initialize() { GlanceView.initialize(); }

    function onReadingReceived() as Void {
        WatchUi.requestUpdate();
    }

    // Render from cache immediately, but ask the phone for fresher data when the
    // stored reading is five minutes old. Throttle repeated glance visits.
    function onShow() as Void {
        var now = Time.now().value();
        var reading = Storage.getValue("reading");
        var timestamp = reading instanceof Dictionary ? reading["ts"] : null;
        var lastRequest = Storage.getValue("lastGlanceRequest");
        var isStale = !(timestamp instanceof Number) || (now - timestamp) >= 300;
        var canRequest = !(lastRequest instanceof Number) || (now - lastRequest) >= 30;
        if (isStale && canRequest) {
            Storage.setValue("lastGlanceRequest", now);
            try {
                Communications.transmit(
                    { "v" => 1, "cmd" => "refresh", "source" => "glance" },
                    null,
                    new GlanceRefreshConnectionListener()
                );
            } catch (error) {
                Storage.setValue("glanceRequestError", 1);
            }
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        GlanceView.onUpdate(dc);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_GLANCE, compactText(null, "ACTUALITZANT", "ACTUALIZANDO", "UPDATING"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var ageMinutes = (Time.now().value() - reading["ts"]) / 60;
        var miniMedTimestamp = reading["mu"];
        var miniMedAgeMinutes = miniMedTimestamp instanceof Number ? (Time.now().value() - miniMedTimestamp) / 60 : null;
        var miniMedIsStale = miniMedAgeMinutes instanceof Number && miniMedAgeMinutes > 10;
        var valueY = dc.getHeight() * 0.29;
        var ageY = dc.getHeight() * 0.82;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() * 0.43, valueY, Graphics.FONT_LARGE, reading["sg"].toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        drawTrendArrow(dc, reading["trend"], dc.getWidth() * 0.72, valueY, 18);

        dc.setColor(miniMedIsStale || ageMinutes > 10 ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (miniMedIsStale) {
            dc.drawText(dc.getWidth() * 0.54, dc.getHeight() * 0.73, Graphics.FONT_GLANCE, compactText(reading, "Sense dades servidor", "Sin datos servidor", "No server data"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(dc.getWidth() * 0.54, dc.getHeight() * 0.88, Graphics.FONT_GLANCE, "CareLink: " + miniMedAgeMinutes.toString() + " min", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            var agePrefix = compactText(reading, "actualitzat fa ", "actualizado hace ", "updated ");
            var ageSuffix = compactText(reading, " min", " min", " min ago");
            dc.drawText(dc.getWidth() * 0.54, ageY, Graphics.FONT_GLANCE, agePrefix + ageMinutes.toString() + ageSuffix, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    private function compactText(reading, catalan, spanish, english) {
        var systemLanguage = System.getDeviceSettings().systemLanguage;
        if (systemLanguage == System.LANGUAGE_SPA) { return spanish; }
        if (systemLanguage == System.LANGUAGE_ENG) { return english; }
        if (reading instanceof Dictionary && reading["lang"] != null && reading["lang"].equals("ca")) { return catalan; }
        if (reading instanceof Dictionary && reading["lang"] != null && reading["lang"].equals("es")) { return spanish; }
        return english;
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

(:glance)
class GlanceRefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { Storage.setValue("glanceRequestError", 0); }
    function onError() as Void { Storage.setValue("glanceRequestError", 1); }
}
