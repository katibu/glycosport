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

    // Render from cache immediately and always ask the phone for a fresh value
    // when the user opens the compact glance. Throttle duplicate lifecycle
    // callbacks that Garmin can emit within a few seconds.
    function onShow() as Void {
        var now = Time.now().value();
        var lastRequest = Storage.getValue("lastGlanceRequest");
        var canRequest = !(lastRequest instanceof Number) || (now - lastRequest) >= 10;
        if (canRequest) {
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
        var age = Freshness.ageSeconds(reading["ts"], Time.now().value());
        if (age == null) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_GLANCE, "--", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var ageMinutes = age / 60;
        var miniMedTimestamp = reading["mu"];
        var miniMedAgeMinutes = miniMedTimestamp instanceof Number ? (Time.now().value() - miniMedTimestamp) / 60 : null;
        var miniMedIsStale = miniMedAgeMinutes instanceof Number && miniMedAgeMinutes * 60 > Freshness.RECENT_SECONDS;
        var valueY = dc.getHeight() * 0.29;
        var ageY = dc.getHeight() * 0.82;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (age > Freshness.DELAYED_SECONDS) {
            // A stale value is never shown as the current figure.
            dc.drawText(dc.getWidth() * 0.43, valueY, Graphics.FONT_LARGE, "--", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            var valueColor = GlucoseColor.forReading(reading);
            dc.setColor(valueColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dc.getWidth() * 0.43, valueY, Graphics.FONT_LARGE, glucoseText(reading), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            drawTrendArrow(dc, reading["trend"], dc.getWidth() * 0.72, valueY, 18, valueColor);
        }

        dc.setColor(miniMedIsStale || age > Freshness.RECENT_SECONDS ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (miniMedIsStale) {
            dc.drawText(dc.getWidth() * 0.54, dc.getHeight() * 0.73, Graphics.FONT_GLANCE, compactText(reading, "Sense dades servidor", "Sin datos servidor", "No server data"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(dc.getWidth() * 0.54, dc.getHeight() * 0.88, Graphics.FONT_GLANCE, "CareLink: " + miniMedAgeMinutes.toString() + " min", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            var agePrefix = compactText(reading, "actualitzat fa ", "actualizado hace ", "updated ");
            var ageSuffix = compactText(reading, " min", " min", " min ago");
            var ageText = agePrefix + ageMinutes.toString() + ageSuffix;
            // Centred at 54 % of the width: it has 46 % on its right. Large
            // AMOLED glance fonts do not fit the full sentence, so keep "2 min".
            if (dc.getTextWidthInPixels(ageText, Graphics.FONT_GLANCE) / 2 > dc.getWidth() * 0.44) {
                ageText = ageMinutes.toString() + " min";
            }
            dc.drawText(dc.getWidth() * 0.54, ageY, Graphics.FONT_GLANCE, ageText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // sg is always mg/dL; `unit` is only the display preference.
    private function glucoseText(reading) {
        var unit = reading["unit"];
        if (unit != null && unit.equals("mmol") && reading["sg"] instanceof Number) {
            return (reading["sg"] / 18.016).format("%.1f");
        }
        return reading["sg"].toString();
    }

    private function compactText(reading, catalan, spanish, english) {
        var systemLanguage = System.getDeviceSettings().systemLanguage;
        if (systemLanguage == System.LANGUAGE_SPA) { return spanish; }
        if (systemLanguage == System.LANGUAGE_ENG) { return english; }
        if (reading instanceof Dictionary && reading["lang"] != null && reading["lang"].equals("ca")) { return catalan; }
        if (reading instanceof Dictionary && reading["lang"] != null && reading["lang"].equals("es")) { return spanish; }
        return english;
    }

    private function drawTrendArrow(dc as Graphics.Dc, trend, x, y, size, color) as Void {
        var direction = 0;
        if (trend != null) {
            if (trend.equals("doubleUp") || trend.equals("up") || trend.equals("upRight")) { direction = -1; }
            if (trend.equals("doubleDown") || trend.equals("down") || trend.equals("downRight")) { direction = 1; }
        }

        dc.setPenWidth(5);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (direction == 0) {
            dc.drawLine(x - size, y, x + size, y);
            dc.drawLine(x + size, y, x + size - 9, y - 8);
            dc.drawLine(x + size, y, x + size - 9, y + 8);
        } else {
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
