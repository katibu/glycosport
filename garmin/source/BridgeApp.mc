using Toybox.Application;
using Toybox.Application.Storage;
using Toybox.Time;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.WatchUi;

class BridgeApp extends Application.AppBase {
    private var _phoneMessageHandler as Method(msg as Communications.PhoneAppMessage) as Void;

    function initialize() {
        AppBase.initialize();
        _phoneMessageHandler = method(:onPhoneMessage);
        Communications.registerForPhoneAppMessages(_phoneMessageHandler);
    }

    function getInitialView() {
        SampleReading.seed();
        var view = new BridgeView();
        return [ view, new BridgeInputDelegate(view) ];
    }

    // Only accept the small, versioned, read-only glucose payload.
    function onPhoneMessage(message as Communications.PhoneAppMessage) as Void {
        // Diagnostic: when the phone last reached this field, even if rejected.
        Storage.setValue("lastPhoneMessage", Time.now().value());
        var data = message.data;
        if (data == null || !(data instanceof Dictionary)) {
            return;
        }

        var version = data["v"];
        var glucose = data["sg"];
        var timestamp = data["ts"];
        if (version != 1 || !(glucose instanceof Number) || glucose <= 0 || !(timestamp instanceof Number)) {
            return;
        }

        Storage.setValue("reading", data);
        WatchUi.requestUpdate();
    }
}

function getApp() as BridgeApp {
    return Application.getApp() as BridgeApp;
}
