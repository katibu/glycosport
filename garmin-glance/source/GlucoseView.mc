using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.WatchUi;

class GlucoseView extends WatchUi.View {
    function initialize() { View.initialize(); }

    function onShow() as Void {
        Communications.transmit({ "v" => 1, "cmd" => "refresh" }, null, new RefreshConnectionListener());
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
        var ageMinutes = (Time.now().value() - reading["ts"]) / 60;
        dc.drawText(dc.getWidth() / 2, 38, Graphics.FONT_XTINY, "GLUCOSA", Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(dc.getWidth() * 0.45, 66, Graphics.FONT_NUMBER_THAI_HOT, glucose.toString(), Graphics.TEXT_JUSTIFY_CENTER);
        drawTrendArrow(dc, reading["trend"], dc.getWidth() * 0.72, 113, 24);
        drawHistory(dc, reading["h"]);
        dc.setColor(ageMinutes > 10 ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() - 48, Graphics.FONT_SMALL, "actualitzat fa " + ageMinutes.toString() + " min", Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function drawHistory(dc as Graphics.Dc, history) as Void {
        var left = 48;
        var right = dc.getWidth() - 48;
        var top = 205;
        var bottom = dc.getHeight() - 82;

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_BLACK);
        dc.setPenWidth(1);
        dc.drawLine(left, top, left, bottom);
        dc.drawLine(left, bottom, right, bottom);

        if (history == null || !(history instanceof Array) || history.size() < 2) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_BLACK);
            dc.drawText(dc.getWidth() / 2, (top + bottom) / 2, Graphics.FONT_XTINY, "HISTORIAL EN PREPARACIO", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var minimum = 10000;
        var maximum = 0;
        for (var i = 0; i < history.size(); i += 1) {
            var sample = history[i];
            if (sample instanceof Array && sample.size() >= 2 && sample[1] instanceof Number) {
                if (sample[1] < minimum) { minimum = sample[1]; }
                if (sample[1] > maximum) { maximum = sample[1]; }
            }
        }
        if (maximum <= 0 || minimum == 10000) { return; }
        if (maximum - minimum < 40) {
            var middle = (maximum + minimum) / 2;
            minimum = middle - 20;
            maximum = middle + 20;
        } else {
            minimum -= 10;
            maximum += 10;
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(left, top - 18, Graphics.FONT_XTINY, maximum.toString(), Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(left, bottom + 4, Graphics.FONT_XTINY, minimum.toString(), Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(right, bottom + 4, Graphics.FONT_XTINY, "1 h", Graphics.TEXT_JUSTIFY_RIGHT);

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLACK);
        dc.setPenWidth(4);
        var previousX = 0;
        var previousY = 0;
        var hasPrevious = false;
        for (var index = 0; index < history.size(); index += 1) {
            var point = history[index];
            if (!(point instanceof Array) || point.size() < 2 || !(point[1] instanceof Number)) { continue; }
            var x = left + (((right - left) * index) / (history.size() - 1));
            var y = bottom - (((bottom - top) * (point[1] - minimum)) / (maximum - minimum));
            if (hasPrevious) { dc.drawLine(previousX, previousY, x, y); }
            dc.fillCircle(x, y, 4);
            previousX = x;
            previousY = y;
            hasPrevious = true;
        }
        dc.setPenWidth(1);
    }

    private function drawTrendArrow(dc as Graphics.Dc, trend, x, y, size) as Void {
        var direction = 0;
        if (trend != null) {
            if (trend.equals("doubleUp") || trend.equals("up") || trend.equals("upRight")) { direction = -1; }
            if (trend.equals("doubleDown") || trend.equals("down") || trend.equals("downRight")) { direction = 1; }
        }
        dc.setPenWidth(6);
        if (direction == 0) {
            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_BLACK);
            dc.drawLine(x - size, y, x + size, y);
            dc.drawLine(x + size, y, x + size - 11, y - 10);
            dc.drawLine(x + size, y, x + size - 11, y + 10);
        } else {
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_BLACK);
            var endY = y + (direction * size);
            dc.drawLine(x, y - (direction * size), x, endY);
            dc.drawLine(x, endY, x - 10, endY - (direction * 11));
            dc.drawLine(x, endY, x + 10, endY - (direction * 11));
        }
        dc.setPenWidth(1);
    }
}

class RefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { }
    function onError() as Void { }
}
