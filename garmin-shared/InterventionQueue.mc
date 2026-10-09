using Toybox.Lang;

// The data field's queue of carbohydrate/insulin entries waiting for the
// phone. No screen or storage here, so the tests can run it.
module InterventionQueue {
    const MAX_SIZE = 20;

    // Append an entry; past MAX_SIZE the oldest entries go.
    function add(pending as Lang.Array, payload as Lang.Dictionary) as Lang.Array {
        pending.add(payload);
        return pending.size() > MAX_SIZE ? pending.slice(pending.size() - MAX_SIZE, null) : pending;
    }

    // The send of entry (ts, kind) finished: drop it, or move it to the back
    // when it failed. A late or repeated answer for an entry that is already
    // gone changes nothing, so it can never drop a different entry.
    function settle(pending as Lang.Array, ts, kind, success as Lang.Boolean) as Lang.Array {
        var kept = [];
        var sent = null;
        for (var i = 0; i < pending.size(); i += 1) {
            var entry = pending[i];
            if (sent == null && entry instanceof Lang.Dictionary && entry["ts"] == ts
                    && kind != null && kind.equals(entry["kind"])) {
                sent = entry;
            } else {
                kept.add(entry);
            }
        }
        if (sent != null && !success) { kept.add(sent); }
        return kept;
    }
}
