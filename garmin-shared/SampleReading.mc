using Toybox.Application.Storage;
using Toybox.Lang;
using Toybox.Time;

// A realistic reading for the simulator, so store screenshots show real
// screens. Only debug builds contain it: release (-r) builds keep the
// empty stub below and never write anything. The sample replaces no
// reading or an earlier sample, never a real reading (not even an old one).
(:debug, :glance)
module SampleReading {
    function seed() as Void {
        // A real reading, however old, is never replaced: a debug build on a real watch
        // must not show a made-up value as current. Only an earlier sample is refreshed.
        var now = Time.now().value();
        var stored = Storage.getValue("reading");
        if (stored != null && !(stored instanceof Lang.Dictionary && stored["sample"] == 1)) { return; }
        var values = [138, 141, 146, 150, 152, 151, 148, 144, 139, 134, 131, 128];
        var history = [];
        for (var i = 0; i < values.size(); i += 1) {
            history.add([now - (values.size() - 1 - i) * 300, values[i]]);
        }
        Storage.setValue("reading", {
            "v" => 1, "sg" => 128, "unit" => "mgdl", "trend" => "downRight",
            "ts" => now - 120, "received" => now - 60, "status" => "ok", "lang" => "ca",
            "rl" => 70, "rh" => 180, "h" => history, "tt" => 45,
            "iob" => 1.4, "tir" => 78, "hi" => 16, "lo" => 6, "avg" => 142,
            "ru" => 112.5, "pb" => 80, "ss" => "OK", "sb" => 64, "sd" => 5040,
            "sc" => 380, "sf" => 0, "sr" => 1, "mu" => now - 150, "sample" => 1
        });
    }
}

(:release, :glance)
module SampleReading {
    function seed() as Void {}
}
