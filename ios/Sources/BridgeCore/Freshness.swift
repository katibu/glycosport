import Foundation

public enum ReadingFreshness: Equatable, Sendable { case recent, delayed, stale, invalid }

/// The single freshness rule for the whole project: iPhone UI, Garmin
/// delivery and both Connect IQ apps (which mirror these two constants).
/// Informative display thresholds only, not medical recommendations.
public struct FreshnessPolicy: Equatable, Sendable {
    public static let standard = FreshnessPolicy()
    /// A source timestamp this far ahead of the phone clock is tolerated as
    /// clock skew; anything later is treated as an invalid timestamp.
    public static let clockSkewTolerance: TimeInterval = 2 * 60

    public var recentThrough: TimeInterval
    public var delayedThrough: TimeInterval

    public init(recentThrough: TimeInterval = 10 * 60, delayedThrough: TimeInterval = 15 * 60) {
        self.recentThrough = recentThrough
        self.delayedThrough = delayedThrough
    }

    public func classify(sourceTimestamp: Date, now: Date) -> ReadingFreshness {
        let age = now.timeIntervalSince(sourceTimestamp)
        guard age >= -Self.clockSkewTolerance else { return .invalid }
        if age <= recentThrough { return .recent }
        if age <= delayedThrough { return .delayed }
        return .stale
    }

    /// A reading may be shown as a current value (and sent to Garmin) only
    /// while it is recent or delayed.
    public func isDisplayable(sourceTimestamp: Date, now: Date) -> Bool {
        switch classify(sourceTimestamp: sourceTimestamp, now: now) {
        case .recent, .delayed: true
        case .stale, .invalid: false
        }
    }
}
