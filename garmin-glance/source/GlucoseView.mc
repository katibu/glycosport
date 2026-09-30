using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Time;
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

    // Each detail page calls onShow while swiping; share the glance's
    // 10-second throttle so browsing does not flood the phone.
    function onShow() as Void {
        var now = Time.now().value();
        var lastRequest = Storage.getValue("lastGlanceRequest");
        if (lastRequest instanceof Number && now - lastRequest < 10) { return; }
        Storage.setValue("lastGlanceRequest", now);
        try {
            Communications.transmit({ "v" => 1, "cmd" => "refresh" }, null, new RefreshConnectionListener());
        } catch (error) {
            // The next page view or background event will ask again.
        }
    }

    // Layout was drawn for the Enduro 3 (280 px); px() scales it to any screen.
    private var _k = 1.0;
    private var _chartTop = 0;
    private function px(value) { return (value * _k).toNumber(); }

    function onUpdate(dc as Graphics.Dc) as Void {
        _k = dc.getHeight() / 280.0;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_LARGE, "--", Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(dc.getWidth() / 2, (dc.getHeight() / 2) + px(45), Graphics.FONT_SMALL, localized(Rez.Strings.NoData), Graphics.TEXT_JUSTIFY_CENTER);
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
        var age = Freshness.ageSeconds(reading["ts"], Time.now().value());
        dc.drawText(dc.getWidth() / 2, px(18), Graphics.FONT_XTINY, localized(Rez.Strings.GlucoseHeader), Graphics.TEXT_JUSTIFY_CENTER);
        if (age == null || age > Freshness.DELAYED_SECONDS) {
            // An old value is never the main figure on screen.
            dc.drawText(dc.getWidth() / 2, px(42), Graphics.FONT_NUMBER_MEDIUM, "--", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            var valueColor = GlucoseColor.forReading(reading);
            dc.setColor(valueColor, Graphics.COLOR_BLACK);
            var text = glucose.toString();
            dc.drawText(dc.getWidth() * 0.44, px(42), Graphics.FONT_NUMBER_MEDIUM, text, Graphics.TEXT_JUSTIFY_CENTER);
            // The arrow follows the number's real width, which differs per watch font.
            var arrowX = dc.getWidth() * 0.44 + dc.getTextWidthInPixels(text, Graphics.FONT_NUMBER_MEDIUM) / 2 + px(14) + px(17);
            drawTrendArrow(dc, reading["trend"], arrowX, px(76), px(17), valueColor);
        }
        // Big AMOLED number fonts are taller than the Enduro 3's: keep the age
        // and the chart below the digits' real bottom.
        var numberBottom = px(42) + Graphics.getFontHeight(Graphics.FONT_NUMBER_MEDIUM) - Graphics.getFontDescent(Graphics.FONT_NUMBER_MEDIUM);
        var ageY = numberBottom + px(4) > px(98) ? numberBottom + px(4) : px(98);
        _chartTop = ageY + Graphics.getFontHeight(Graphics.FONT_XTINY) + px(2);
        if (age != null) {
            dc.setColor(age > Freshness.RECENT_SECONDS ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dc.getWidth() / 2, ageY, Graphics.FONT_XTINY, (age / 60).toString() + " min", Graphics.TEXT_JUSTIFY_CENTER);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        }
        drawHistory(dc, reading["h"]);
    }

    private function drawMetricsPage(dc as Graphics.Dc, reading) as Void {
        dc.drawText(dc.getWidth() / 2, px(18), Graphics.FONT_XTINY, localized(Rez.Strings.MetricsHeader), Graphics.TEXT_JUSTIFY_CENTER);
        drawMetric(dc, px(72), localized(Rez.Strings.Average), valueWithSuffix(reading["avg"], ""));
        drawMetric(dc, px(116), localized(Rez.Strings.ActiveInsulin), valueWithSuffix(reading["iob"], " U"));
        drawMetric(dc, px(160), localized(Rez.Strings.TemporaryTarget), minutesText(reading["tt"]));
        drawMetric(dc, px(204), localized(Rez.Strings.InRange), valueWithSuffix(reading["tir"], "%"));
    }

    private function drawHistory(dc as Graphics.Dc, history) as Void {
        var left = px(75);
        var right = dc.getWidth() - px(75);
        var top = _chartTop > px(116) ? _chartTop : px(116);
        var bottom = px(205);

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_BLACK);
        dc.setPenWidth(1);
        dc.drawLine(left, top, left, bottom);
        dc.drawLine(left, bottom, right, bottom);

        if (history == null || !(history instanceof Array) || history.size() < 2) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_BLACK);
            dc.drawText(dc.getWidth() / 2, (top + bottom) / 2, Graphics.FONT_XTINY, localized(Rez.Strings.HistoryPending), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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
        // The maximum sits left of the axis, clear of the reading's age above.
        dc.drawText(left - px(6), top, Graphics.FONT_XTINY, maximum.toString(), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(right, bottom + px(5), Graphics.FONT_XTINY, "1 h", Graphics.TEXT_JUSTIFY_RIGHT);

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLACK);
        dc.setPenWidth(px(4) > 1 ? px(4) : 1);
        var previousX = 0;
        var previousY = 0;
        var hasPrevious = false;
        for (var index = 0; index < history.size(); index += 1) {
            var point = history[index];
            if (!(point instanceof Array) || point.size() < 2 || !(point[1] instanceof Number)) { continue; }
            var x = left + (((right - left) * index) / (history.size() - 1));
            var y = bottom - (((bottom - top) * (point[1] - minimum)) / (maximum - minimum));
            if (hasPrevious) { dc.drawLine(previousX, previousY, x, y); }
            dc.fillCircle(x, y, px(4));
            previousX = x;
            previousY = y;
            hasPrevious = true;
        }
        dc.setPenWidth(1);
    }

    private function drawSensorPage(dc as Graphics.Dc, reading) as Void {
        dc.drawText(dc.getWidth() / 2, px(18), Graphics.FONT_XTINY, localized(Rez.Strings.SensorHeader), Graphics.TEXT_JUSTIFY_CENTER);
        drawSensorRow(dc, px(58), localized(Rez.Strings.State), safeText(reading["ss"]));
        drawSensorRow(dc, px(96), localized(Rez.Strings.Battery), valueWithSuffix(reading["sb"], "%"));
        drawSensorRemainingRow(dc, px(134), reading["sd"]);
        drawSensorRow(dc, px(172), localized(Rez.Strings.Calibration), calibrationText(reading));
        drawSensorRow(dc, px(210), localized(Rez.Strings.Connection), connectionText(reading["sr"]));
    }

    private function drawPumpPage(dc as Graphics.Dc, reading) as Void {
        dc.drawText(dc.getWidth() / 2, px(18), Graphics.FONT_XTINY, localized(Rez.Strings.PumpHeader), Graphics.TEXT_JUSTIFY_CENTER);
        drawMetric(dc, px(47), localized(Rez.Strings.Insulin), valueWithSuffix(reading["ru"], " U"));
        drawMetric(dc, px(70), localized(Rez.Strings.Battery), valueWithSuffix(reading["pb"], "%"));
        dc.drawText(dc.getWidth() / 2, px(100), Graphics.FONT_XTINY, localized(Rez.Strings.TimeInRange24), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawRangeBar(dc, px(116), reading["lo"], reading["tir"], reading["hi"]);
        drawColoredMetric(dc, px(145), localized(Rez.Strings.Above), reading["hi"], Graphics.COLOR_YELLOW);
        drawColoredMetric(dc, px(168), localized(Rez.Strings.InRange), reading["tir"], Graphics.COLOR_GREEN);
        drawColoredMetric(dc, px(191), localized(Rez.Strings.Below), reading["lo"], Graphics.COLOR_RED);
        drawMetric(dc, px(214), localized(Rez.Strings.Average), valueWithSuffix(reading["avg"], ""));
    }

    private function drawRangeBar(dc as Graphics.Dc, y, below, inRange, above) as Void {
        var left = px(62);
        var width = dc.getWidth() - px(124);
        var height = px(15);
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
        dc.drawText(dc.getWidth() / 2, y, Graphics.FONT_XTINY, localized(Rez.Strings.ChangeIn) + "  " + remainingTimeText(value), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function safeText(value) {
        if (value == null) { return "--"; }
        if (value.toString().equals("OK") || value.toString().equals("CORRECTE")) { return localized(Rez.Strings.Correct); }
        if (value.toString().equals("ERROR_MESSAGE")) { return "ERROR"; }
        return value.toString();
    }

    private function valueWithSuffix(value, suffix) {
        if (value == null) { return "--"; }
        // Insulin arrives as a decimal; show one digit, not "1.400000".
        if (value instanceof Lang.Float || value instanceof Lang.Double) { return value.format("%.1f") + suffix; }
        return value.toString() + suffix;
    }

    private function minutesText(value) {
        if (value == null || !(value instanceof Number)) { return "--"; }
        if (value < 60) { return Lang.format(localized(Rez.Strings.Minutes), [value]); }
        return Lang.format(localized(Rez.Strings.HoursMinutes), [value / 60, value % 60]);
    }

    private function remainingTimeText(value) {
        if (value == null || !(value instanceof Number)) { return "--"; }
        if (value <= 0) { return localized(Rez.Strings.Now); }
        // MiniMed Mobile displays any partial remaining day as a full day.
        var days = (value + 1439) / 1440;
        var hours = (value % 1440) / 60;
        if (days > 0) { return Lang.format(localized(Rez.Strings.Days), [days]); }
        return Lang.format(localized(Rez.Strings.HoursMinutes), [hours, value % 60]);
    }

    private function calibrationText(reading) {
        if (reading["sf"] == 1) { return localized(Rez.Strings.NoCalibration); }
        return minutesText(reading["sc"]);
    }

    private function connectionText(value) {
        if (value == 1) { return localized(Rez.Strings.Connected); }
        if (value == 0) { return localized(Rez.Strings.NoSignal); }
        return "--";
    }

    private function drawTrendArrow(dc as Graphics.Dc, trend, x, y, size, color) as Void {
        var direction = 0;
        if (trend != null) {
            if (trend.equals("doubleUp") || trend.equals("up") || trend.equals("upRight")) { direction = -1; }
            if (trend.equals("doubleDown") || trend.equals("down") || trend.equals("downRight")) { direction = 1; }
        }
        dc.setPenWidth(px(6));
        dc.setColor(color, Graphics.COLOR_BLACK);
        if (direction == 0) {
            dc.drawLine(x - size, y, x + size, y);
            dc.drawLine(x + size, y, x + size - px(11), y - px(10));
            dc.drawLine(x + size, y, x + size - px(11), y + px(10));
        } else {
            var endY = y + (direction * size);
            dc.drawLine(x, y - (direction * size), x, endY);
            dc.drawLine(x, endY, x - px(10), endY - (direction * px(11)));
            dc.drawLine(x, endY, x + px(10), endY - (direction * px(11)));
        }
        dc.setPenWidth(1);
    }

    private function localized(resource) { return WatchUi.loadResource(resource).toString(); }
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
