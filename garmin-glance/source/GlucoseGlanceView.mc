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
            // Cleared by the app when any phone message arrives.
            if (!(Storage.getValue("phoneWaitSince") instanceof Number)) {
                Storage.setValue("phoneWaitSince", now);
            }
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
            dc.drawText(dc.getWidth() * 0.43, valueY, Graphics.FONT_LARGE, GlucoseDraw.text(reading), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            GlucoseDraw.trendArrow(dc, reading["trend"], dc.getWidth() * 0.72, valueY, 18, 5, valueColor);
        }

        dc.setColor(phoneIsSilent() || miniMedIsStale || age > Freshness.RECENT_SECONDS ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (phoneIsSilent()) {
            // iOS does not relaunch an app the user closed: tell them why nothing updates.
            dc.drawText(dc.getWidth() * 0.54, dc.getHeight() * 0.73, Graphics.FONT_GLANCE, compactText(reading, "Obre Glycosport", "Abre Glycosport", "Open Glycosport"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(dc.getWidth() * 0.54, dc.getHeight() * 0.88, Graphics.FONT_GLANCE, compactText(reading, "i comprova cobertura", "y revisa cobertura", "and check signal"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else if (miniMedIsStale) {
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

    // A glance request has gone unanswered for 2 min and the phone has been
    // silent for 10 min (a request answered from the phone's memory sends nothing).
    private function phoneIsSilent() {
        var now = Time.now().value();
        var waitSince = Storage.getValue("phoneWaitSince");
        var phoneAt = Storage.getValue("phoneAt");
        return waitSince instanceof Number && now - waitSince >= 120
            && (!(phoneAt instanceof Number) || now - phoneAt >= 600);
    }

    private function compactText(reading, catalan, spanish, english) {
        var systemLanguage = System.getDeviceSettings().systemLanguage;
        if (systemLanguage == System.LANGUAGE_SPA) { return spanish; }
        if (systemLanguage == System.LANGUAGE_ENG) { return english; }
        if (reading instanceof Dictionary && reading["lang"] != null && reading["lang"].equals("ca")) { return catalan; }
        if (reading instanceof Dictionary && reading["lang"] != null && reading["lang"].equals("es")) { return spanish; }
        return english;
    }

}

(:glance)
class GlanceRefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { Storage.setValue("glanceRequestError", 0); }
    function onError() as Void { Storage.setValue("glanceRequestError", 1); }
}
