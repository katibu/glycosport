using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Math;
using Toybox.Sensor;
using Toybox.Activity;
using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Time;
using Toybox.UserProfile;
using Toybox.WatchUi;

class BridgeView extends WatchUi.DataField {
    private var lastActivitySample = -60000;
    private var lastTimerState = null;
    private var lastRefreshRequest = 0;
    private var rrIntervals = [];
    private var currentHRV = null;

    function initialize() {
        DataField.initialize();
    }

    function onLayout(dc as Graphics.Dc) as Void {
    }

    function compute(info as Activity.Info) as Void {
        // Activity telemetry is optional. It must never be allowed to break the
        // glucose data field if a profile value or the BLE mailbox is unavailable.
        try {
            sendActivitySample(info);
        } catch (error) {
        }
        requestReadingIfDue();
    }

    private function sendActivitySample(info as Activity.Info) as Void {
        var state = info.timerState;
        var elapsed = info.elapsedTime;
        if (state == null || elapsed == null) { return; }
        var stateChanged = lastTimerState == null || state != lastTimerState;
        lastTimerState = state;
        if (!stateChanged && (state != Activity.TIMER_STATE_ON || elapsed - lastActivitySample < 60000)) { return; }
        lastActivitySample = elapsed;

        var payload = {
            "v" => 1, "cmd" => "activity", "ts" => Time.now().value(),
            "state" => state, "elapsed" => elapsed,
            "hr" => info.currentHeartRate, "ahr" => info.averageHeartRate,
            "pwr" => info.currentPower, "apwr" => info.averagePower,
            "spd" => info.currentSpeed, "cad" => info.currentCadence,
            "dist" => info.elapsedDistance, "cal" => info.calories,
            "alt" => info.altitude, "asc" => info.totalAscent
        };
        if (info.startTime != null) { payload["start"] = info.startTime.value(); }
        if (currentHRV != null) { payload["hrv"] = currentHRV; }
        if (info.currentLocation != null) {
            var coordinates = info.currentLocation.toDegrees();
            if (coordinates != null && coordinates.size() >= 2) {
                payload["lat"] = coordinates[0];
                payload["lon"] = coordinates[1];
            }
        }
        try {
            var sport = UserProfile.getCurrentSport2();
            if (sport != null && sport.size() >= 2) {
                payload["sport"] = sport[0];
                payload["sub"] = sport[1];
            }
            if (info.currentHeartRate != null) {
                var zones = UserProfile.getHeartRateZones(UserProfile.getCurrentSport());
                payload["zone"] = heartRateZone(info.currentHeartRate, zones);
            }
        } catch (error) {
            // Activity metrics remain useful even if profile data is unavailable.
        }
        try {
            Communications.transmit(payload, null, new RefreshConnectionListener());
        } catch (error) {
            // Garmin can temporarily reject foreground data-field messages.
            // The next minute will retry without affecting glucose rendering.
        }
    }

    private function heartRateZone(heartRate, zones) {
        if (zones == null || zones.size() < 6) { return null; }
        for (var index = 1; index <= 5; index += 1) {
            if (heartRate <= zones[index]) { return index; }
        }
        return 5;
    }

    function onShow() as Void {
        startHRVSampling();
        requestReading(true);
    }

    function onHide() as Void {
        try {
            Sensor.unregisterSensorDataListener();
        } catch (error) {
        }
    }

    private function startHRVSampling() as Void {
        try {
            Sensor.registerSensorDataListener(method(:onSensorData), {
                :period => 1,
                :heartBeatIntervals => { :enabled => true }
            });
        } catch (error) {
            // HRV is optional: glucose and the remaining activity metrics must continue.
        }
    }

    function onSensorData(data as Sensor.SensorData) as Void {
        if (data.heartRateData == null || data.heartRateData.heartBeatIntervals == null) { return; }
        var incoming = data.heartRateData.heartBeatIntervals;
        for (var index = 0; index < incoming.size(); index += 1) {
            var interval = incoming[index];
            if (interval instanceof Number && interval >= 250 && interval <= 2000) {
                rrIntervals.add(interval);
            }
        }
        while (rrIntervals.size() > 120) { rrIntervals.remove(0); }
        currentHRV = rmssd(rrIntervals);
    }

    private function rmssd(intervals) {
        if (intervals.size() < 3) { return null; }
        var sum = 0.0;
        var count = 0;
        for (var index = 1; index < intervals.size(); index += 1) {
            var difference = intervals[index] - intervals[index - 1];
            sum += difference * difference;
            count += 1;
        }
        return count > 0 ? Math.sqrt(sum / count) : null;
    }

    private function requestReadingIfDue() as Void {
        var now = Time.now().value();
        if (lastRefreshRequest == 0 || now - lastRefreshRequest >= 300) {
            requestReading(false);
        }
    }

    private function requestReading(force) as Void {
        var now = Time.now().value();
        if (!force && lastRefreshRequest != 0 && now - lastRefreshRequest < 300) { return; }
        // Avoid duplicate onShow callbacks while still allowing a deliberate
        // reopen to request a new reading.
        if (force && lastRefreshRequest != 0 && now - lastRefreshRequest < 10) { return; }
        lastRefreshRequest = now;
        try {
            Communications.transmit({ "v" => 1, "cmd" => "refresh", "source" => "datafield" }, null, new RefreshConnectionListener());
        } catch (error) {
            // compute() will retry once the five-minute interval is due.
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_LARGE, "--", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            if (dc.getHeight() >= 70) {
                dc.drawText(dc.getWidth() / 2, (dc.getHeight() / 2) + 24, Graphics.FONT_XTINY, localized(Rez.Strings.NoData), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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
        drawReading(dc, glucose, reading["trend"], reading["tt"], ageMinutes, isStale);
    }

    private function drawReading(dc as Graphics.Dc, glucose, trend, temporaryTarget, ageMinutes, isStale) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var compact = height < 70;
        var medium = height < 130;
        var glucoseX = compact ? width * 0.27 : width * 0.43;
        var glucoseY = compact ? height / 2 : (medium ? height * 0.36 : height * 0.34);
        var glucoseFont = medium ? Graphics.FONT_LARGE : Graphics.FONT_NUMBER_MEDIUM;

        if (!compact) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_BLACK);
            dc.drawText(width / 2, medium ? 9 : 16, Graphics.FONT_XTINY, localized(Rez.Strings.Glyco), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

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
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
            dc.drawText(width / 2, medium ? height * 0.67 : height * 0.64, Graphics.FONT_XTINY, Lang.format(localized(Rez.Strings.TemporaryTarget), [temporaryTargetText(temporaryTarget)]), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(isStale ? Graphics.COLOR_RED : Graphics.COLOR_LT_GRAY, Graphics.COLOR_BLACK);
            var ageText = Lang.format(localized(isStale ? Rez.Strings.StaleReadingAge : Rez.Strings.ReadingAge), [ageMinutes]);
            dc.drawText(width / 2, medium ? height * 0.87 : height * 0.81, Graphics.FONT_XTINY, ageText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    private function temporaryTargetText(value) {
        if (value == null || !(value instanceof Number)) { return localized(Rez.Strings.NotActive); }
        if (value <= 0) { return localized(Rez.Strings.Finished); }
        if (value < 60) { return Lang.format(localized(Rez.Strings.Minutes), [value]); }
        return Lang.format(localized(Rez.Strings.HoursMinutes), [value / 60, value % 60]);
    }

    private function localized(resource) { return WatchUi.loadResource(resource).toString(); }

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
