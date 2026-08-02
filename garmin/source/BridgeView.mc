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
        setLayout(Rez.Layouts.MainLayout(dc));
    }

    function compute(info as Activity.Info) as Void {
    }

    function onShow() as Void {
        Communications.transmit({ "v" => 1, "cmd" => "refresh" }, null, new RefreshConnectionListener());
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var label = View.findDrawableById("ValueLabel") as WatchUi.Text;
        var reading = Storage.getValue("reading");
        if (reading == null || !(reading instanceof Dictionary)) {
            label.setText("--\nNO DATA");
            View.onUpdate(dc);
            return;
        }

        var glucose = reading["sg"];
        var timestamp = reading["ts"];
        var trend = trendText(reading["trend"]);
        var age = Time.now().value() - timestamp;
        var ageMinutes = age / 60;
        var state = age > 600 ? "STALE" : trend;
        label.setText(glucose.toString() + " " + state + " " + ageMinutes.toString() + "m");
        View.onUpdate(dc);
    }

    function trendText(trend) {
        if (trend == null) { return "?"; }
        if (trend.equals("doubleUp")) { return "UP++"; }
        if (trend.equals("up")) { return "UP"; }
        if (trend.equals("upRight")) { return "UP+"; }
        if (trend.equals("flat")) { return "FLAT"; }
        if (trend.equals("downRight")) { return "DOWN-"; }
        if (trend.equals("down")) { return "DOWN"; }
        if (trend.equals("doubleDown")) { return "DOWN--"; }
        return "?";
    }
}

class RefreshConnectionListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { }
    function onError() as Void { }
}
