using Toybox.Application;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.WatchUi;

class GlucoseGlanceApp extends Application.AppBase {
    private var _phoneMessageHandler as Method(msg as Communications.PhoneAppMessage) as Void;
    private var _glanceView;

    function initialize() {
        AppBase.initialize();
        _phoneMessageHandler = method(:onPhoneMessage);
        Communications.registerForPhoneAppMessages(_phoneMessageHandler);
    }

    function getInitialView() {
        return [ new GlucoseView() ];
    }

    function getGlanceView() {
        _glanceView = new GlucoseGlanceView();
        return [ _glanceView ];
    }

    function onPhoneMessage(message as Communications.PhoneAppMessage) as Void {
        var data = message.data;
        if (data == null || !(data instanceof Dictionary)) { return; }
        var version = data["v"];
        var glucose = data["sg"];
        var timestamp = data["ts"];
        if (version != 1 || !(glucose instanceof Number) || glucose <= 0 || !(timestamp instanceof Number)) { return; }
        Storage.setValue("reading", data);
        if (_glanceView != null) {
            _glanceView.onReadingReceived();
        } else {
            WatchUi.requestUpdate();
        }
    }
}

function getApp() as GlucoseGlanceApp {
    return Application.getApp() as GlucoseGlanceApp;
}
