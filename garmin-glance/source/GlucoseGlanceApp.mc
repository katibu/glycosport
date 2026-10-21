using Toybox.Application;
using Toybox.Application.Storage;
using Toybox.Background;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.System;
using Toybox.Time;
using Toybox.WatchUi;

class GlucoseGlanceApp extends Application.AppBase {
    private var _phoneMessageHandler as Method(msg as Communications.PhoneAppMessage) as Void;
    private var _glanceView;

    function initialize() {
        AppBase.initialize();
        _phoneMessageHandler = method(:onPhoneMessage);
        Communications.registerForPhoneAppMessages(_phoneMessageHandler);
    }

    // Views only: initialize() also runs in the background process, which
    // does not load SampleReading.
    function getInitialView() {
        SampleReading.seed();
        listenInBackground();
        if (WatchUi has :ViewLoop) {
            var factory = new GlucosePageFactory();
            var viewLoop = new WatchUi.ViewLoop(factory, {
                :page => 0,
                :wrap => false,
                :color => Graphics.COLOR_WHITE
            });
            return [viewLoop, new GlucoseViewLoopDelegate(viewLoop)];
        }
        var view = new GlucoseView(0);
        return [view, new GlucoseInputDelegate(view)];
    }

    function getGlanceView() {
        SampleReading.seed();
        listenInBackground();
        _glanceView = new GlucoseGlanceView();
        return [ _glanceView ];
    }

    function getServiceDelegate() {
        return [ new GlucoseBackgroundDelegate() ];
    }

    // A phone message to an app that is not open waits on the watch, and once that store is full
    // the watch accepts nothing more from the phone. With this event every message wakes the
    // background service, which hands it over at once (onBackgroundData) instead of letting it wait.
    private function listenInBackground() as Void {
        if (Background has :registerForPhoneAppMessageEvent) {
            Background.registerForPhoneAppMessageEvent();
        }
    }

    function onPhoneMessage(message as Communications.PhoneAppMessage) as Void {
        handlePhoneData(message.data);
    }

    function onBackgroundData(data) as Void {
        handlePhoneData(data);
    }

    private function handlePhoneData(data) as Void {
        if (data == null || !(data instanceof Dictionary)) { return; }
        Storage.setValue("phoneAt", Time.now().value());
        Storage.deleteValue("phoneWaitSince");
        var version = data["v"];
        var command = data["cmd"];
        if (version == 1 && command != null && command.equals("config")) {
            configureBackground(data["enabled"], data["interval"]);
            return;
        }
        var glucose = data["sg"];
        var timestamp = data["ts"];
        if (version != 1 || !(glucose instanceof Number) || glucose <= 0 || !(timestamp instanceof Number)) { return; }
        Storage.setValue("reading", data);
        if (_glanceView != null) {
            _glanceView.onReadingReceived();
        }
    }

    private function configureBackground(enabled, interval) as Void {
        var safeEnabled = enabled == 1;
        var safeInterval = interval instanceof Number ? interval : 5;
        if (safeInterval != 5 && safeInterval != 10 && safeInterval != 15 && safeInterval != 30) {
            safeInterval = 5;
        }
        Storage.setValue("autoEnabled", safeEnabled ? 1 : 0);
        Storage.setValue("autoInterval", safeInterval);
        Background.deleteTemporalEvent();
        if (safeEnabled) {
            try {
                Background.registerForTemporalEvent(new Time.Duration(safeInterval * 60));
            } catch (error) {
                Storage.setValue("autoError", 1);
            }
        }
    }
}

class GlucosePageFactory extends WatchUi.ViewLoopFactory {
    function initialize() { ViewLoopFactory.initialize(); }

    function getView(page) {
        return [new GlucoseView(page), new GlucosePageDelegate()];
    }

    function getSize() { return 4; }
}

class GlucosePageDelegate extends WatchUi.BehaviorDelegate {
    function initialize() { BehaviorDelegate.initialize(); }
}

class GlucoseViewLoopDelegate extends WatchUi.ViewLoopDelegate {
    private var _viewLoop;

    function initialize(viewLoop) {
        ViewLoopDelegate.initialize(viewLoop);
        _viewLoop = viewLoop;
    }

    function onNextView() {
        _viewLoop.changeView(WatchUi.ViewLoop.DIRECTION_NEXT);
        return true;
    }

    function onPreviousView() {
        _viewLoop.changeView(WatchUi.ViewLoop.DIRECTION_PREVIOUS);
        return true;
    }
}

(:background)
class GlucoseBackgroundDelegate extends System.ServiceDelegate {
    function initialize() { ServiceDelegate.initialize(); }

    function onPhoneAppMessage(msg as Communications.PhoneAppMessage) as Void {
        Background.exit(msg.data);
    }

    function onTemporalEvent() as Void {
        if (Storage.getValue("autoEnabled") != 1) {
            Background.exit(false);
            return;
        }
        Communications.transmit(
            { "v" => 1, "cmd" => "refresh", "source" => "background" },
            null,
            new BackgroundRefreshListener()
        );
    }
}

(:background)
class BackgroundRefreshListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { Background.exit(true); }
    function onError() as Void { Background.exit(false); }
}

function getApp() as GlucoseGlanceApp {
    return Application.getApp() as GlucoseGlanceApp;
}
