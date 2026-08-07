using Toybox.Graphics;
using Toybox.Activity;
using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Time;
using Toybox.WatchUi;

class BridgeView extends WatchUi.DataField {
    function initialize() {
        DataField.initialize();
    }

    function onLayout(dc as Graphics.Dc) as Void {
    }

    function compute(info as Activity.Info) as Void {
    }

    function onShow() as Void {
        Communications.transmit({ "v" => 1, "cmd" => "refresh" }, null, new RefreshConnectionListener());
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_LARGE, "--", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            if (dc.getHeight() >= 70) {
                dc.drawText(dc.getWidth() / 2, (dc.getHeight() / 2) + 24, Graphics.FONT_XTINY, "SENSE DADES", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
            return;
        }

        var glucose = reading["sg"];
        var timestamp = reading["ts"];
        if (!(glucose instanceof Number) || !(timestamp instanceof Number)) { return; }
        var age = Time.now().value() - timestamp;
        if (age < 0) { age = 0; }
        var ageMinutes = age / 60;
        var isStale = age > 600;
        drawReading(dc, glucose, reading["trend"], ageMinutes, isStale);
    }

    private function drawReading(dc as Graphics.Dc, glucose, trend, ageMinutes, isStale) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var compact = height < 70;
        var medium = height < 130;
        var glucoseX = compact ? width * 0.27 : width * 0.43;
        var glucoseY = compact ? height / 2 : (medium ? height * 0.43 : height * 0.40);
        var glucoseFont = medium ? Graphics.FONT_LARGE : Graphics.FONT_NUMBER_MEDIUM;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(glucoseX, glucoseY, glucoseFont, glucose.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var arrowX = compact ? width * 0.60 : width * 0.72;
        var arrowY = compact ? height / 2 : glucoseY;
        var arrowSize = compact ? 10 : (medium ? 15 : 20);
        drawTrendArrow(dc, trend, arrowX, arrowY, arrowSize);

        dc.setColor(isStale ? Graphics.COLOR_RED : Graphics.COLOR_LT_GRAY, Graphics.COLOR_BLACK);
        if (compact) {
            dc.drawText(width * 0.84, height / 2, Graphics.FONT_XTINY, ageMinutes.toString() + "m", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            var ageText = isStale ? "DADES DE FA " + ageMinutes.toString() + " MIN" : "FA " + ageMinutes.toString() + " MIN";
            dc.drawText(width / 2, height * 0.76, Graphics.FONT_XTINY, ageText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    private function drawTrendArrow(dc as Graphics.Dc, trend, x, y, size) as Void {
        var direction = 0;
        var diagonal = false;
        var doubleArrow = false;
        if (trend != null) {
            if (trend.equals("up") || trend.equals("upRight") || trend.equals("doubleUp")) { direction = -1; }
            if (trend.equals("down") || trend.equals("downRight") || trend.equals("doubleDown")) { direction = 1; }
            diagonal = trend.equals("upRight") || trend.equals("downRight");
            doubleArrow = trend.equals("doubleUp") || trend.equals("doubleDown");
        }
        dc.setColor(direction == 0 ? Graphics.COLOR_GREEN : Graphics.COLOR_RED, Graphics.COLOR_BLACK);
        dc.setPenWidth(4);
        if (direction == 0) {
            dc.drawLine(x - size, y, x + size, y);
            dc.drawLine(x + size, y, x + size - 7, y - 6);
            dc.drawLine(x + size, y, x + size - 7, y + 6);
        } else if (diagonal) {
            var endX = x + size;
            var endY = y + direction * size;
            dc.drawLine(x - size, y - direction * size, endX, endY);
            dc.drawLine(endX, endY, endX - 9, endY - direction * 2);
            dc.drawLine(endX, endY, endX - 2, endY - direction * 9);
        } else {
            var endY = y + direction * size;
            dc.drawLine(x, y - direction * size, x, endY);
            dc.drawLine(x, endY, x - 7, endY - direction * 8);
            dc.drawLine(x, endY, x + 7, endY - direction * 8);
            if (doubleArrow) {
                var secondY = endY - direction * 10;
                dc.drawLine(x, secondY, x - 7, secondY - direction * 8);
                dc.drawLine(x, secondY, x + 7, secondY - direction * 8);
            }
        }
        dc.setPenWidth(1);
    }
}

class RefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { }
    function onError() as Void { }
}
