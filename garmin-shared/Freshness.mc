using Toybox.Lang;

// Shared by the Data Field and the Glance. Mirrors FreshnessPolicy in
// ios/Sources/BridgeCore/Freshness.swift and
// docs/data-contract.md. Change all three together.
(:glance)
module Freshness {
    const RECENT_SECONDS = 600;
    const DELAYED_SECONDS = 900;
    const CLOCK_SKEW_SECONDS = 120;

    // Age of a reading in seconds, or null when its timestamp is later than
    // the watch clock beyond normal skew: such a value is never shown as current.
    function ageSeconds(timestamp, now as Lang.Number) as Lang.Number or Null {
        if (!(timestamp instanceof Lang.Number)) { return null; }
        var age = now - timestamp;
        if (age < -CLOCK_SKEW_SECONDS) { return null; }
        return age < 0 ? 0 : age;
    }
}
