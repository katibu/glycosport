using Toybox.Lang;
using Toybox.Test;

// Test builds only: monkeyc -t, then monkeydo <prg> <device> -t.
(:test)
module QueueFixture {
    function entry(ts, kind) as Lang.Dictionary {
        return { "v" => 1, "cmd" => "intervention", "ts" => ts, "kind" => kind, "amount" => 1 };
    }
}

(:test)
function repeatedAnswerKeepsNextEntry(logger as Test.Logger) as Lang.Boolean {
    var pending = [QueueFixture.entry(100, "insulin"), QueueFixture.entry(200, "carbohydrates")];
    pending = InterventionQueue.settle(pending, 100, "insulin", true);
    pending = InterventionQueue.settle(pending, 100, "insulin", true);
    Test.assertEqual(1, pending.size());
    Test.assertEqual(200, pending[0]["ts"]);
    return true;
}

(:test)
function failedEntryMovesToBack(logger as Test.Logger) as Lang.Boolean {
    var pending = [QueueFixture.entry(100, "insulin"), QueueFixture.entry(200, "carbohydrates")];
    pending = InterventionQueue.settle(pending, 100, "insulin", false);
    Test.assertEqual(2, pending.size());
    Test.assertEqual(200, pending[0]["ts"]);
    Test.assertEqual(100, pending[1]["ts"]);
    return true;
}

(:test)
function queueKeepsNewestTwenty(logger as Test.Logger) as Lang.Boolean {
    var pending = [] as Lang.Array;
    for (var i = 1; i <= 25; i += 1) { pending = InterventionQueue.add(pending, QueueFixture.entry(i, "carbohydrates")); }
    Test.assertEqual(20, pending.size());
    Test.assertEqual(6, pending[0]["ts"]);
    Test.assertEqual(25, pending[19]["ts"]);
    return true;
}
