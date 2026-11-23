using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Math;
using Toybox.Activity;
using Toybox.Application.Storage;
using Toybox.Application.Properties;
using Toybox.Communications;
using Toybox.System;
using Toybox.Time;
using Toybox.UserProfile;
using Toybox.WatchUi;

// Reading states, from Freshness.mc thresholds.
const STATE_RECENT = 0;
const STATE_DELAYED = 1;
const STATE_STALE = 2;

class BridgeView extends WatchUi.DataField {
    private var lastActivitySample = -60000;
    private var lastTimerState = null;
    private var lastRefreshRequest = 0;
    private var lastInterventionAttempt = 0;
    // Seconds between reading requests while the field is on screen.
    private const REFRESH_SECONDS = 120;
    private var currentStartTime = null;
    private var lastWidth = 0;
    private var armedKind = null;
    private var armedAmount = null;
    private var armedAt = 0;
    private var feedbackText = null;
    private var feedbackUntil = 0;
    private var interventionSending = false;
    private var sendingTs = null;
    private var sendingKind = null;
    // The device's own field background: black on most watches, white by default on Edge.
    private var paper = Graphics.COLOR_BLACK;
    private var ink = Graphics.COLOR_WHITE;
    private var muted = Graphics.COLOR_LT_GRAY;

    function initialize() {
        DataField.initialize();
    }

    function compute(info as Activity.Info) as Void {
        // Activity telemetry is optional. It must never be allowed to break the
        // glucose data field if a profile value or the BLE mailbox is unavailable.
        try {
            sendActivitySample(info);
        } catch (error) {
        }
        requestReading(false);
        flushPendingInterventions();
    }

    private function sendActivitySample(info as Activity.Info) as Void {
        var state = info.timerState;
        var elapsed = info.elapsedTime;
        if (state == null || elapsed == null) { return; }
        if (info.startTime != null) { currentStartTime = info.startTime.value(); }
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
        requestReading(true);
    }

    private function requestReading(force) as Void {
        var now = Time.now().value();
        if (!force && lastRefreshRequest != 0 && now - lastRefreshRequest < REFRESH_SECONDS) { return; }
        // Avoid duplicate onShow callbacks while still allowing a deliberate
        // reopen to request a new reading.
        if (force && lastRefreshRequest != 0 && now - lastRefreshRequest < 10) { return; }
        lastRefreshRequest = now;
        try {
            Communications.transmit({ "v" => 1, "cmd" => "refresh", "source" => "datafield" }, null, new RefreshConnectionListener());
        } catch (error) {
            // compute() will retry once the interval is due.
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        lastWidth = dc.getWidth();
        paper = getBackgroundColor() == Graphics.COLOR_WHITE ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        var light = paper == Graphics.COLOR_WHITE;
        ink = light ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE;
        muted = light ? Graphics.COLOR_DK_GRAY : Graphics.COLOR_LT_GRAY;
        dc.setColor(ink, paper);
        dc.clear();
        var now = Time.now().value();
        if (feedbackText != null && now <= feedbackUntil) {
            if (armedKind != null) {
                drawInterventionEditor(dc);
                return;
            }
            dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.40, Graphics.FONT_SMALL,
                feedbackText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(muted, paper);
            dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.64, Graphics.FONT_XTINY,
                localized(Rez.Strings.EventSaved),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        if (armedKind != null && now > armedAt + 15) {
            armedKind = null;
            armedAmount = null;
        }
        var reading = Storage.getValue("reading");
        var age = null;
        if (reading instanceof Dictionary && reading["sg"] instanceof Number) {
            age = Freshness.ageSeconds(reading["ts"], now);
        }
        if (age == null) {
            // Nothing received, an invalid message or a timestamp from the
            // future: never a zero and never a blank field.
            drawNoData(dc);
            return;
        }
        var state = STATE_RECENT;
        if (age > Freshness.DELAYED_SECONDS) {
            state = STATE_STALE;
        } else if (age > Freshness.RECENT_SECONDS) {
            state = STATE_DELAYED;
        }
        var data = reading as Lang.Dictionary;
        // `tt` is the time left when the reading was taken; count down the minutes since.
        var tt = data["tt"] instanceof Lang.Number ? (data["tt"] as Lang.Number) - age / 60 : null;
        var color = GlucoseColor.forReading(data);
        var valueColor = color == Graphics.COLOR_WHITE ? ink : color;
        // Edge: read from further away, so its own bolder layout; fields too small for it keep the watch layout.
        var iob = data["iob"] instanceof Lang.Float || data["iob"] instanceof Lang.Number ? data["iob"] : null;
        if (System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_RECTANGLE
            && drawEdgeReading(dc, GlucoseDraw.text(data), data["trend"], tt, iob, age / 60, state, valueColor)) {
            return;
        }
        drawReading(dc, GlucoseDraw.text(data), data["trend"], tt, age / 60, state, valueColor);
    }

    // Edge layout, after cyclists' feedback: the biggest bold number that fits, solid arrows like Garmin's
    // ascent/descent fields, one info line (age | IOB, or the temporary target without IOB) and larger
    // CH/insulin buttons at the edges. Returns false when the field is too small for it.
    private function drawEdgeReading(dc as Graphics.Dc, glucose, trend, temporaryTarget, iob, ageMinutes, state, valueColor) as Lang.Boolean {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var stale = state == STATE_STALE;
        var number = stale ? "--" : glucose;
        var extra = iob != null
            ? "IOB " + iob.toFloat().format("%.2f") + " U"
            : Lang.format(localized(Rez.Strings.TemporaryTarget), [temporaryTargetText(temporaryTarget)]);
        var age = Lang.format(localized(Rez.Strings.ReadingAge), [ageMinutes]);
        // Longest first; a stale reading keeps its value in the info line.
        var infos = stale
            ? [glucose + "  " + Lang.format(localized(Rez.Strings.StaleReadingAge), [ageMinutes]), glucose + "  " + age, glucose + "  " + ageMinutes + "m"]
            : [age + "  |  " + extra, age, ageMinutes + "m"];
        _k = width / 240.0 < 1.3 ? 1.3 : width / 240.0;
        var iconZone = px(34);   // width kept free for each button
        var iconHeight = px(18);
        var gap = px(3);
        var numberFonts = [Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD];
        var infoFonts = [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];
        // The whole info line first (a smaller font before a shorter text), then the biggest number that fits.
        for (var i = 0; i < infos.size(); i += 1) {
        for (var n = 0; n < numberFonts.size(); n += 1) {
            var font = numberFonts[n];
            var numberHeight = Graphics.getFontAscent(font);
            var size = numberHeight * 0.36;
            var numberWidth = dc.getTextWidthInPixels(number, font);
            var groupWidth = numberWidth + (stale ? 0 : px(10) + size * 2.4);
            if (groupWidth > width * 0.94) { continue; }
            for (var f = 0; f < infoFonts.size(); f += 1) {
                var infoFont = infoFonts[f];
                var line = Graphics.getFontAscent(infoFont) + px(2);
                var total = numberHeight + gap + (line > iconHeight ? line : iconHeight);
                if (total > height * 0.96) { continue; }
                if (dc.getTextWidthInPixels(infos[i], infoFont) + px(6) > width - 2 * iconZone) { continue; }
                var info = infos[i];

                var top = (height - total) / 2;
                var numberY = top + numberHeight / 2;
                var rowY = top + numberHeight + gap + (line > iconHeight ? line : iconHeight) / 2;
                var numberX = (width - groupWidth) / 2 + numberWidth / 2;
                dc.setColor(stale ? ink : valueColor, paper);
                dc.drawText(stale ? width / 2 : numberX, numberY, font, number, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                if (!stale) {
                    solidArrow(dc, trend, numberX + numberWidth / 2 + px(10) + size * 1.2, numberY, size, valueColor);
                }
                if (state == STATE_RECENT) {
                    dc.setColor(ink, paper);
                    dc.drawText(width / 2, rowY, infoFont, info, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                } else {
                    var box = dc.getTextDimensions(info, infoFont);
                    dc.setColor(Graphics.COLOR_ORANGE, paper);
                    dc.fillRoundedRectangle(width / 2 - box[0] / 2 - px(3), rowY - box[1] / 2, box[0] + px(6), box[1], px(3));
                    dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                    dc.drawText(width / 2, rowY, infoFont, info, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                }
                // At the edges, where the whole left/right halves are already the tap targets.
                drawCarbohydrateAction(dc, px(17), rowY);
                drawInsulinAction(dc, width - px(14), rowY);
                return true;
            }
        }
        }
        return false;
    }

    // A filled arrow like the ascent/descent icons of Garmin's own fields; `size` is half its length.
    private function solidArrow(dc as Graphics.Dc, trend, x, y, size, color) as Void {
        var angle = 1.5708;   // flat, pointing right
        var count = 1;
        if (trend != null) {
            if (trend.equals("down") || trend.equals("doubleDown")) { angle = 0.0; }
            if (trend.equals("up") || trend.equals("doubleUp")) { angle = 3.1416; }
            if (trend.equals("downRight")) { angle = 0.7854; }
            if (trend.equals("upRight")) { angle = 2.3562; }
            if (trend.equals("doubleDown") || trend.equals("doubleUp")) { count = 2; }
        }
        var shaft = size * 0.22;
        var headHalf = size * 0.55;
        var headLength = size * 0.9;
        // The arrow pointing down, then turned: x' = x cos a + y sin a, y' = -x sin a + y cos a.
        var shape = [[-shaft, -size], [shaft, -size], [shaft, size - headLength], [headHalf, size - headLength],
                     [0, size], [-headHalf, size - headLength], [-shaft, size - headLength]];
        var cos = Math.cos(angle);
        var sin = Math.sin(angle);
        var offset = count == 2 ? headHalf + px(2) : 0;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var a = 0; a < count; a += 1) {
            var cx = x + (count == 2 ? (a == 0 ? -offset : offset) : 0);
            var points = [];
            for (var i = 0; i < shape.size(); i += 1) {
                var px0 = shape[i][0];
                var py0 = shape[i][1];
                points.add([cx + px0 * cos + py0 * sin, y - px0 * sin + py0 * cos]);
            }
            dc.fillPolygon(points);
        }
    }

    private function drawNoData(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, paper);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_LARGE, "--", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (dc.getHeight() >= 70) {
            dc.setColor(ink, paper);
            dc.drawText(dc.getWidth() / 2, (dc.getHeight() / 2) + 24, Graphics.FONT_XTINY, localized(Rez.Strings.NoData), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Amber label with dark text: readable on the MIP display in sunlight.
    private function drawBadge(dc as Graphics.Dc, x, y, text) as Void {
        var size = dc.getTextDimensions(text, Graphics.FONT_XTINY);
        var badgeWidth = size[0] + 10;
        var badgeHeight = size[1];
        dc.setColor(Graphics.COLOR_ORANGE, paper);
        dc.fillRoundedRectangle(x - badgeWidth / 2, y - badgeHeight / 2, badgeWidth, badgeHeight, 4);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_ORANGE);
        dc.drawText(x, y, Graphics.FONT_XTINY, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function handleTap(x) as Lang.Boolean {
        if (lastWidth <= 0) { return false; }
        var now = Time.now().value();
        if (armedKind != null && armedAmount != null && now - armedAt <= 15) {
            if (x < lastWidth / 3) {
                adjustArmedAmount(-1);
                armedAt = now;
                updateArmedFeedback();
                feedbackUntil = now + 15;
            } else if (x > (lastWidth * 2) / 3) {
                adjustArmedAmount(1);
                armedAt = now;
                updateArmedFeedback();
                feedbackUntil = now + 15;
            } else {
                var saved = saveIntervention(armedKind, armedAmount, now);
                var savedKind = armedKind;
                armedKind = null;
                armedAmount = null;
                feedbackText = saved
                    ? (savedKind.equals("carbohydrates")
                        ? localized(Rez.Strings.CarbsSaved)
                        : localized(Rez.Strings.InsulinSaved))
                    : localized(Rez.Strings.EventSaveFailed);
                feedbackUntil = now + 4;
            }
        } else {
            armedKind = x < lastWidth / 2 ? "carbohydrates" : "insulin";
            armedAmount = configuredAmount(armedKind);
            armedAt = now;
            updateArmedFeedback();
            feedbackUntil = now + 15;
        }
        WatchUi.requestUpdate();
        return true;
    }

    private function adjustArmedAmount(direction) as Void {
        var step = armedKind.equals("carbohydrates") ? 5 : 0.5;
        var minimum = armedKind.equals("carbohydrates") ? 5 : 0.5;
        var maximum = armedKind.equals("carbohydrates") ? 200 : 50;
        var adjusted = armedAmount + (step * direction);
        if (adjusted < minimum) { adjusted = minimum; }
        if (adjusted > maximum) { adjusted = maximum; }
        armedAmount = adjusted;
    }

    private function updateArmedFeedback() as Void {
        feedbackText = armedKind.equals("carbohydrates")
            ? Lang.format(localized(Rez.Strings.ConfirmCarbs), [armedAmount])
            : Lang.format(localized(Rez.Strings.ConfirmInsulin), [armedAmount.toFloat().format("%.1f")]);   // "1.5 U", not "1.500000 U"
    }

    private function configuredAmount(kind) {
        var key = kind.equals("carbohydrates") ? "carbsAmount" : "insulinAmount";
        var fallback = kind.equals("carbohydrates") ? 10 : 1.0;
        try {
            var value = Properties.getValue(key);
            return value != null && value > 0 ? value : fallback;
        } catch (error) {
            return fallback;
        }
    }

    private function saveIntervention(kind, amount, timestamp) as Lang.Boolean {
        try {
            var payload = {
                "v" => 1, "cmd" => "intervention", "ts" => timestamp,
                "kind" => kind, "amount" => amount
            };
            if (currentStartTime != null) { payload["start"] = currentStartTime; }
            var pending = Storage.getValue("pendingInterventions");
            if (pending == null || !(pending instanceof Array)) { pending = []; }
            Storage.setValue("pendingInterventions", InterventionQueue.add(pending, payload));
            flushPendingInterventions();
            return true;
        } catch (error) {
            return false;
        }
    }

    private function drawInterventionEditor(dc as Graphics.Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var kindColor = armedKind.equals("carbohydrates")
            ? Graphics.COLOR_ORANGE
            : Graphics.COLOR_PURPLE;
        dc.setColor(kindColor, paper);
        dc.drawText(width / 2, height * 0.34, Graphics.FONT_SMALL, feedbackText,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (height < 70) {
            dc.setColor(ink, paper);
            dc.drawText(width / 2, height * 0.72, Graphics.FONT_XTINY,
                localized(Rez.Strings.AdjustAndConfirm),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var controlsY = height * 0.72;
        dc.setColor(ink, paper);
        dc.drawText(width / 6, controlsY, Graphics.FONT_SMALL, "−",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_GREEN, paper);
        dc.drawText(width / 2, controlsY, Graphics.FONT_XTINY, "OK",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(ink, paper);
        dc.drawText((width * 5) / 6, controlsY, Graphics.FONT_SMALL, "+",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // The phone saves an entry but the watch does not always get the
    // confirmation, so one entry could block the queue forever (a 5 September
    // insulin entry did). Sends are 15 s apart, a failed entry moves to the back
    // and the phone ignores duplicates, so nothing blocks the queue and nothing is
    // dropped: an entry stays until the phone confirms it (insulin must not vanish
    // because Garmin Connect was closed). Sends only happen while a phone is connected.
    private function flushPendingInterventions() as Void {
        var now = Time.now().value();
        if (!System.getDeviceSettings().phoneConnected) { return; }
        if (now - lastInterventionAttempt < 15) { return; }
        var pending = Storage.getValue("pendingInterventions");
        if (pending == null || !(pending instanceof Array) || pending.size() == 0) { return; }
        if (interventionSending) {
            if (now - lastInterventionAttempt < 60) { return; }
            // The callback never came: that entry goes to the back so the next one gets a turn.
            pending = InterventionQueue.settle(pending, sendingTs, sendingKind, false);
            Storage.setValue("pendingInterventions", pending);
            interventionSending = false;
            if (pending.size() == 0) { return; }
        }
        if (!(pending[0] instanceof Lang.Dictionary)) {
            pending.remove(pending[0]);
            Storage.setValue("pendingInterventions", pending);
            return;
        }
        var head = pending[0] as Lang.Dictionary;
        lastInterventionAttempt = now;
        sendingTs = head["ts"];
        sendingKind = head["kind"];
        try {
            interventionSending = true;
            Communications.transmit(head, null, new InterventionConnectionListener(self, sendingTs, sendingKind));
        } catch (error) {
            interventionSending = false;
            Storage.setValue("pendingInterventions", InterventionQueue.settle(pending, sendingTs, sendingKind, false));
        }
    }

    function onInterventionTransmitted(ts, kind, success) as Void {
        interventionSending = false;
        var pending = Storage.getValue("pendingInterventions");
        if (!(pending instanceof Array)) { return; }
        Storage.setValue("pendingInterventions", InterventionQueue.settle(pending, ts, kind, success));
    }

    // Fixed sizes were drawn for the Enduro 3 (280 px); px() scales them on
    // larger full-size fields and leaves compact and medium fields as they are.
    private var _k = 1.0;
    private function px(value) { return (value * _k).toNumber(); }

    private function drawReading(dc as Graphics.Dc, glucose, trend, temporaryTarget, ageMinutes, state, valueColor) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var compact = height < 70;
        var medium = height < 130;
        var shortSide = width < height ? width : height;
        _k = !medium && shortSide > 280 ? shortSide / 280.0 : 1.0;
        var stale = state == STATE_STALE;
        var number = stale ? "--" : glucose;
        var targetText = Lang.format(localized(Rez.Strings.TemporaryTarget), [temporaryTargetText(temporaryTarget)]);
        // The stale badge ("128  DATA FROM 17 MIN AGO") is the longest line.
        var ageText = stale
            ? glucose + "  " + Lang.format(localized(Rez.Strings.StaleReadingAge), [ageMinutes])
            : Lang.format(localized(Rez.Strings.ReadingAge), [ageMinutes]);
        // Where the long badge does not fit: "128  20 MIN AGO", then "128  20m".
        var shortAgeText = stale ? glucose + "  " + Lang.format(localized(Rez.Strings.ReadingAge), [ageMinutes]) : ageText;
        var line = dc.getFontHeight(Graphics.FONT_XTINY);
        var icon = px(18);

        // Proportions drawn for the Enduro 3 (280 px). The stale badge takes the wider
        // upper row and the temporary target moves down, so a round screen never clips it.
        var glucoseFont = medium ? Graphics.FONT_LARGE : Graphics.FONT_NUMBER_MEDIUM;
        var glucoseY = medium ? height * 0.36 : height * 0.34;
        var arrowSize = medium ? 15 : px(20);
        var glucoseX = width * 0.43;
        var arrowX = width * 0.72;
        var upperY = medium ? height * 0.67 : height * 0.64;
        var lowerY = medium ? height * 0.80 : height * 0.76;
        var actionY = medium ? height * 0.94 : height * 0.91;
        var showTarget = true;
        var headerY = medium ? 9 : px(16);

        // Whether the proportional layout leaves every row clear of the next one.
        var half = Graphics.getFontAscent(glucoseFont) / 2;
        var fits = glucoseY + half <= upperY - line / 2
            && upperY + line / 2 <= lowerY - line / 2
            && lowerY + line / 2 <= actionY - icon / 2
            && (stale || glucoseX + dc.getTextWidthInPixels(number, glucoseFont) / 2 <= arrowX - arrowSize)
            && dc.getTextWidthInPixels(targetText, Graphics.FONT_XTINY) <= width
            && dc.getTextWidthInPixels(ageText, Graphics.FONT_XTINY) + 10 <= width;
        if (!compact && !fits) {
            // Small fields or large fonts: stack the rows by their real heights instead. First the
            // number takes the smaller font, then the temporary target goes; the age always stays.
            // If even that does not fit, the one-row compact layout is used.
            compact = true;
            var gap = 3;
            var options = medium ? [[Graphics.FONT_LARGE, true], [Graphics.FONT_LARGE, false]]
                : [[Graphics.FONT_NUMBER_MEDIUM, true], [Graphics.FONT_LARGE, true], [Graphics.FONT_LARGE, false]];
            for (var i = 0; i < options.size() && compact; i += 1) {
                var font = options[i][0];
                var withTarget = options[i][1];
                var size = font == Graphics.FONT_LARGE ? 15 : px(20);
                var numberHeight = Graphics.getFontAscent(font);
                var total = numberHeight + gap + (withTarget ? line + gap : 0) + line + gap + icon;
                var groupWidth = dc.getTextWidthInPixels(number, font) + (stale ? 0 : px(8) + 2 * size);
                if (dc.getTextWidthInPixels(ageText, Graphics.FONT_XTINY) + 10 > width * 0.92) { ageText = shortAgeText; }
                if (stale && dc.getTextWidthInPixels(ageText, Graphics.FONT_XTINY) + 10 > width * 0.92) { ageText = glucose + "  " + ageMinutes + "m"; }
                if (total > height || groupWidth > width * 0.92
                    || (withTarget && dc.getTextWidthInPixels(targetText, Graphics.FONT_XTINY) > width * 0.92)
                    || dc.getTextWidthInPixels(ageText, Graphics.FONT_XTINY) + 10 > width * 0.92) { continue; }
                compact = false;
                showTarget = withTarget;
                glucoseFont = font;
                arrowSize = size;
                var top = (height - total) / 2;
                glucoseY = top + numberHeight / 2;
                var numberWidth = dc.getTextWidthInPixels(number, font);
                glucoseX = (width - groupWidth) / 2 + numberWidth / 2;
                arrowX = glucoseX + numberWidth / 2 + px(8) + size;
                upperY = glucoseY + numberHeight / 2 + gap + line / 2;
                lowerY = withTarget ? upperY + line + gap : upperY;
                actionY = top + total - icon / 2;
                headerY = top - gap - line / 2;
            }
        }
        if (compact) {
            glucoseFont = Graphics.FONT_LARGE;
            glucoseX = width * 0.27;
            glucoseY = height / 2;
        }

        // Only where it fits above the number: in small fields the number would cover it.
        var headerFits = headerY - line / 2 >= 0 && headerY + line / 2 <= glucoseY - Graphics.getFontAscent(glucoseFont) / 2;
        if (!compact && headerFits) {
            // Diagnostic header: CH/insulin still queued on the watch, or the
            // time the phone last reached this field.
            var pending = Storage.getValue("pendingInterventions");
            var pendingCount = pending instanceof Lang.Array ? pending.size() : 0;
            var header = localized(Rez.Strings.Glyco);
            var lastPhone = Storage.getValue("lastPhoneMessage");
            if (lastPhone instanceof Lang.Number) {
                var t = Time.Gregorian.info(new Time.Moment(lastPhone), Time.FORMAT_SHORT);
                header = header + "  " + t.hour.format("%02d") + ":" + t.min.format("%02d");
            }
            dc.setColor(pendingCount > 0 ? Graphics.COLOR_ORANGE : muted, paper);
            dc.drawText(width / 2, headerY, Graphics.FONT_XTINY,
                pendingCount > 0 ? "CH/INS " + pendingCount + " >" : header,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        // A stale value is never the main figure: it moves to the small line.
        dc.setColor(stale ? ink : valueColor, paper);
        dc.drawText(stale ? width / 2 : glucoseX, glucoseY, glucoseFont, number, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (!stale) {
            // Two arrows reach further left than one: move the pair right so it keeps its gap to the number.
            var pairShift = (trend instanceof Lang.String && trend.find("double") != null) ? (compact ? 10 : arrowSize) * 0.35 : 0;
            GlucoseDraw.trendArrow(dc, trend, (compact ? width * 0.60 : arrowX) + pairShift, glucoseY, compact ? 10 : arrowSize, px(4), valueColor);
        }

        if (compact) {
            var shortAge = ageMinutes.toString() + "m";
            if (state == STATE_RECENT) {
                dc.setColor(muted, paper);
                dc.drawText(width * 0.84, height / 2, Graphics.FONT_XTINY, shortAge, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            } else {
                drawBadge(dc, width * 0.84, height / 2, shortAge);
            }
        } else {
            var ageY = stale || !showTarget ? upperY : lowerY;
            if (showTarget) {
                dc.setColor(ink, paper);
                dc.drawText(width / 2, stale ? lowerY : upperY, Graphics.FONT_XTINY, targetText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
            if (state == STATE_RECENT) {
                dc.setColor(muted, paper);
                dc.drawText(width / 2, ageY, Graphics.FONT_XTINY, ageText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            } else {
                drawBadge(dc, width / 2, ageY, ageText);
            }

            // Keep actions well inside the round bezel. The whole left/right
            // halves remain tappable, while the icons sit in the safe center.
            drawCarbohydrateAction(dc, width * 0.30, actionY);
            drawInsulinAction(dc, width * 0.70, actionY);
        }
    }

    private function drawCarbohydrateAction(dc as Graphics.Dc, x, y) as Void {
        dc.setColor(Graphics.COLOR_ORANGE, paper);
        dc.setPenWidth(px(2));
        drawPlus(dc, x - px(12), y, px(4));

        // Fork and knife, matching the carbohydrate-entry icon used on iOS.
        dc.drawLine(x + px(2), y - px(2), x + px(2), y + px(8));
        dc.drawLine(x - px(1), y - px(8), x - px(1), y - px(2));
        dc.drawLine(x + px(2), y - px(8), x + px(2), y - px(2));
        dc.drawLine(x + px(5), y - px(8), x + px(5), y - px(2));
        dc.drawLine(x - px(1), y - px(2), x + px(5), y - px(2));

        dc.drawLine(x + px(10), y - px(8), x + px(10), y + px(8));
        dc.drawLine(x + px(13), y - px(8), x + px(13), y + px(1));
        dc.drawLine(x + px(13), y + px(1), x + px(10), y + px(3));
        dc.setPenWidth(1);
    }

    private function drawInsulinAction(dc as Graphics.Dc, x, y) as Void {
        dc.setColor(Graphics.COLOR_PURPLE, paper);
        dc.setPenWidth(px(2));
        drawPlus(dc, x - px(14), y, px(4));

        // Diagonal syringe: parallel barrel, plunger and needle.
        dc.drawLine(x - px(3), y + px(5), x + px(6), y - px(4));
        dc.drawLine(x, y + px(8), x + px(9), y - px(1));
        dc.drawLine(x - px(4), y + px(3), x + px(2), y + px(9));
        dc.drawLine(x + px(4), y - px(6), x + px(11), y + px(1));
        dc.drawLine(x + px(8), y - px(4), x + px(13), y - px(9));
        dc.setPenWidth(1);
    }

    private function drawPlus(dc as Graphics.Dc, x, y, size) as Void {
        dc.drawLine(x - size, y, x + size, y);
        dc.drawLine(x, y - size, x, y + size);
    }

    private function temporaryTargetText(value) {
        if (value == null || !(value instanceof Number)) { return localized(Rez.Strings.NotActive); }
        if (value <= 0) { return localized(Rez.Strings.Finished); }
        if (value < 60) { return Lang.format(localized(Rez.Strings.Minutes), [value]); }
        return Lang.format(localized(Rez.Strings.HoursMinutes), [value / 60, value % 60]);
    }

    private function localized(resource) { return WatchUi.loadResource(resource).toString(); }

}

class BridgeInputDelegate extends WatchUi.InputDelegate {
    private var view;
    function initialize(dataFieldView) {
        InputDelegate.initialize();
        view = dataFieldView;
    }
    function onTap(event as WatchUi.ClickEvent) as Lang.Boolean {
        var coordinates = event.getCoordinates();
        return coordinates != null && coordinates.size() >= 2
            ? view.handleTap(coordinates[0])
            : false;
    }
}

class RefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { }
    function onError() as Void { }
}

class InterventionConnectionListener extends Communications.ConnectionListener {
    private var view;
    private var ts;
    private var kind;
    function initialize(dataFieldView, entryTs, entryKind) {
        ConnectionListener.initialize();
        view = dataFieldView;
        ts = entryTs;
        kind = entryKind;
    }
    function onComplete() as Void { view.onInterventionTransmitted(ts, kind, true); }
    function onError() as Void { view.onInterventionTransmitted(ts, kind, false); }
}
