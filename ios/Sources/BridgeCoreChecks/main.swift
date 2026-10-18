import BridgeCore
import Foundation

enum CheckFailure: Error { case failed(String) }

func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw CheckFailure.failed(message) }
}

do {
    let now = Date(timeIntervalSince1970: 2_000)
    let policy = FreshnessPolicy(recentThrough: 420, delayedThrough: 900)
    try require(policy.classify(sourceTimestamp: now.addingTimeInterval(-420), now: now) == .recent, "límit recent")
    try require(policy.classify(sourceTimestamp: now.addingTimeInterval(-421), now: now) == .delayed, "límit retardat")
    try require(policy.classify(sourceTimestamp: now.addingTimeInterval(-901), now: now) == .stale, "límit obsolet")
    try require(policy.classify(sourceTimestamp: now.addingTimeInterval(FreshnessPolicy.clockSkewTolerance + 1), now: now) == .invalid, "timestamp futur")

    do {
        _ = try GlucoseReading(
            glucose: 0,
            unit: .mgdl,
            trend: .unknown,
            sourceTimestamp: Date(timeIntervalSince1970: 1_000),
            receivedTimestamp: Date(timeIntervalSince1970: 1_001),
            status: .unavailable
        )
        throw CheckFailure.failed("una lectura zero no s'ha rebutjat")
    } catch GlucoseReading.ValidationError.invalidGlucose {
        // Resultat esperat.
    }

    let json = #"{"v":1,"sg":112,"unit":"mgdl","trend":"downRight","ts":1785349200,"received":1785349320,"status":"ok"}"#
    let reading = try JSONDecoder().decode(GlucoseReading.self, from: Data(json.utf8))
    try require(reading.sourceTimestamp.timeIntervalSince1970 == 1_785_349_200, "timestamp de font Unix")
    try require(reading.receivedTimestamp.timeIntervalSince1970 == 1_785_349_320, "timestamp de recepció Unix")
    print("BridgeCoreChecks: totes les comprovacions han passat")
} catch {
    fputs("BridgeCoreChecks: ERROR: \(error)\n", stderr)
    exit(1)
}

