import Foundation

public enum ReadingFreshness: Equatable, Sendable { case recent, delayed, stale, invalid }

public struct FreshnessPolicy: Equatable, Sendable {
    public var recentThrough: TimeInterval
    public var delayedThrough: TimeInterval

    public init(recentThrough: TimeInterval = 7 * 60, delayedThrough: TimeInterval = 15 * 60) {
        self.recentThrough = recentThrough
        self.delayedThrough = delayedThrough
    }

    public func classify(sourceTimestamp: Date, now: Date) -> ReadingFreshness {
        let age = now.timeIntervalSince(sourceTimestamp)
        guard age >= 0 else { return .invalid }
        if age <= recentThrough { return .recent }
        if age <= delayedThrough { return .delayed }
        return .stale
    }
}

