using Toybox.Application;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.WatchUi;

class GlucoseGlanceApp extends Application.AppBase {
    private var _phoneMessageHandler as Method(msg as Communications.PhoneAppMessage) as Void;

    function initialize() {
        AppBase.initialize();
        _phoneMessageHandler = method(:onPhoneMessage);
        Communications.registerForPhoneAppMessages(_phoneMessageHandler);
    }

    function getInitialView() {
        return [ new GlucoseView() ];
    }

    function getGlanceView() {
        return [ new GlucoseGlanceView() ];
    }

    function onPhoneMessage(message as Communications.PhoneAppMessage) as Void {
        var data = message.data;
        if (data == null || !(data instanceof Dictionary)) { return; }
        var version = data["v"];
        var glucose = data["sg"];
        var timestamp = data["ts"];
        if (version != 1 || !(glucose instanceof Number) || glucose <= 0 || !(timestamp instanceof Number)) { return; }
        Storage.setValue("reading", data);
        WatchUi.requestUpdate();
    }
}

function getApp() as GlucoseGlanceApp {
    return Application.getApp() as GlucoseGlanceApp;
}
