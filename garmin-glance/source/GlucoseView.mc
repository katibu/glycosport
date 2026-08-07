using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.WatchUi;

class GlucoseView extends WatchUi.View {
    private var _page = 0;

    function initialize(page) {
        View.initialize();
        _page = page;
    }

    function nextPage() as Void {
        _page = (_page + 1) % 4;
        WatchUi.requestUpdate();
    }

    function previousPage() as Void {
        _page = (_page + 3) % 4;
        WatchUi.requestUpdate();
    }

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
        if (_page == 3) {
            drawSensorPage(dc, reading);
            return;
        }
        if (_page == 2) {
            drawPumpPage(dc, reading);
            return;
        }
        if (_page == 1) {
            drawMetricsPage(dc, reading);
            return;
        }
        drawGlucosePage(dc, reading);
    }

    private function drawGlucosePage(dc as Graphics.Dc, reading) as Void {
        var glucose = reading["sg"];
        dc.drawText(dc.getWidth() / 2, 18, Graphics.FONT_XTINY, "GLUCOSA  1/4", Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(dc.getWidth() * 0.44, 42, Graphics.FONT_NUMBER_MEDIUM, glucose.toString(), Graphics.TEXT_JUSTIFY_CENTER);
        drawTrendArrow(dc, reading["trend"], dc.getWidth() * 0.70, 76, 17);
        drawHistory(dc, reading["h"]);
    }

    private function drawMetricsPage(dc as Graphics.Dc, reading) as Void {
        dc.drawText(dc.getWidth() / 2, 18, Graphics.FONT_XTINY, "METRIQUES  2/4", Graphics.TEXT_JUSTIFY_CENTER);
        drawMetric(dc, 72, "MITJANA:", valueWithSuffix(reading["avg"], ""));
        drawMetric(dc, 116, "INSULINA ACT.:", valueWithSuffix(reading["iob"], " U"));
        drawMetric(dc, 160, "OBJECTIU TEMP.:", minutesText(reading["tt"]));
        drawMetric(dc, 204, "EN RANG:", valueWithSuffix(reading["tir"], "%"));
    }

    private function drawHistory(dc as Graphics.Dc, history) as Void {
        var left = 75;
        var right = dc.getWidth() - 75;
        var top = 116;
        var bottom = 205;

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
        dc.drawText(left, top - 17, Graphics.FONT_XTINY, maximum.toString(), Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(right, bottom + 5, Graphics.FONT_XTINY, "1 h", Graphics.TEXT_JUSTIFY_RIGHT);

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

    private function drawSensorPage(dc as Graphics.Dc, reading) as Void {
        dc.drawText(dc.getWidth() / 2, 18, Graphics.FONT_XTINY, "SENSOR  4/4", Graphics.TEXT_JUSTIFY_CENTER);
        drawSensorRow(dc, 58, "ESTAT", safeText(reading["ss"]));
        drawSensorRow(dc, 96, "BATERIA", valueWithSuffix(reading["sb"], "%"));
        drawSensorRemainingRow(dc, 134, reading["sd"]);
        drawSensorRow(dc, 172, "CALIBRACIO", calibrationText(reading));
        drawSensorRow(dc, 210, "CONNEXIO", connectionText(reading["sr"]));
    }

    private function drawPumpPage(dc as Graphics.Dc, reading) as Void {
        dc.drawText(dc.getWidth() / 2, 18, Graphics.FONT_XTINY, "BOMBA  3/4", Graphics.TEXT_JUSTIFY_CENTER);
        drawMetric(dc, 47, "INSULINA:", valueWithSuffix(reading["ru"], " U"));
        drawMetric(dc, 70, "BATERIA:", valueWithSuffix(reading["pb"], "%"));
        dc.drawText(dc.getWidth() / 2, 91, Graphics.FONT_XTINY, "TEMPS EN RANG", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(dc.getWidth() / 2, 106, Graphics.FONT_XTINY, "DARRERES 24 H", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawRangeBar(dc, 121, reading["lo"], reading["tir"], reading["hi"]);
        drawColoredMetric(dc, 148, "PER SOBRE:", reading["hi"], Graphics.COLOR_YELLOW);
        drawColoredMetric(dc, 170, "EN RANG:", reading["tir"], Graphics.COLOR_GREEN);
        drawColoredMetric(dc, 192, "PER SOTA:", reading["lo"], Graphics.COLOR_RED);
        drawMetric(dc, 214, "PROMIG:", valueWithSuffix(reading["avg"], ""));
    }

    private function drawRangeBar(dc as Graphics.Dc, y, below, inRange, above) as Void {
        var left = 62;
        var width = dc.getWidth() - 124;
        var height = 15;
        if (!(below instanceof Number) || !(inRange instanceof Number) || !(above instanceof Number)) {
            dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_BLACK);
            dc.fillRectangle(left, y, width, height);
            return;
        }
        var total = below + inRange + above;
        if (total <= 0) { return; }
        var belowWidth = (width * below) / total;
        var rangeWidth = (width * inRange) / total;
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_BLACK);
        dc.fillRectangle(left, y, belowWidth, height);
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_BLACK);
        dc.fillRectangle(left + belowWidth, y, rangeWidth, height);
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_BLACK);
        dc.fillRectangle(left + belowWidth + rangeWidth, y, width - belowWidth - rangeWidth, height);
    }

    private function drawColoredMetric(dc as Graphics.Dc, y, label, value, color) as Void {
        dc.setColor(color, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, y, Graphics.FONT_XTINY, label + " " + valueWithSuffix(value, "%"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawMetric(dc as Graphics.Dc, y, label, value) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, y, Graphics.FONT_XTINY, label + " " + value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawSensorRow(dc as Graphics.Dc, y, label, value) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, y, Graphics.FONT_XTINY, label + "  " + value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawSensorRemainingRow(dc as Graphics.Dc, y, value) as Void {
        var isUrgent = value instanceof Number && value < 1440;
        dc.setColor(isUrgent ? Graphics.COLOR_RED : Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, y, Graphics.FONT_XTINY, "CANVI EN  " + remainingTimeText(value), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function safeText(value) {
        if (value == null) { return "--"; }
        if (value.toString().equals("ERROR_MESSAGE")) { return "ERROR"; }
        return value.toString();
    }

    private function valueWithSuffix(value, suffix) {
        return value == null ? "--" : value.toString() + suffix;
    }

    private function minutesText(value) {
        if (value == null || !(value instanceof Number)) { return "--"; }
        if (value < 60) { return value.toString() + " min"; }
        return (value / 60).toString() + " h " + (value % 60).toString() + " min";
    }

    private function remainingTimeText(value) {
        if (value == null || !(value instanceof Number)) { return "--"; }
        if (value <= 0) { return "ARA"; }
        // MiniMed Mobile displays any partial remaining day as a full day.
        var days = (value + 1439) / 1440;
        var hours = (value % 1440) / 60;
        if (days > 0) { return days.toString() + " DIES"; }
        return hours.toString() + " h " + (value % 60).toString() + " min";
    }

    private function calibrationText(reading) {
        if (reading["sf"] == 1) { return "SENSE CAL."; }
        return minutesText(reading["sc"]);
    }

    private function connectionText(value) {
        if (value == 1) { return "CONNECTAT"; }
        if (value == 0) { return "SENSE SENYAL"; }
        return "--";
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

class GlucoseInputDelegate extends WatchUi.InputDelegate {
    private var _view;

    function initialize(view) {
        InputDelegate.initialize();
        _view = view;
    }

    function onSelect() { _view.nextPage(); return true; }
    function onNextPage() { _view.nextPage(); return true; }
    function onPreviousPage() { _view.previousPage(); return true; }
    function onTap(event) { _view.nextPage(); return true; }
}

class RefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { }
    function onError() as Void { }
}
