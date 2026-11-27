import ActivityKit
import Foundation

/// Data shown by the workout Live Activity on the Lock Screen and in the Dynamic Island.
/// Compiled into both the app and the widget extension.
/// `nonisolated` so the conformance can be used from ActivityKit's concurrent APIs
/// when the app target defaults to MainActor isolation.
nonisolated struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable {
            case working
            case resting
            case paused
            case complete
        }

        var phase: Phase
        var exerciseName: String
        var setNumber: Int
        var targetSets: Int
        var detail: String
        var restEndsAt: Date?
        var restTotalSeconds: Int
        var nextUp: String?
    }

    var dayID: UUID
    var dayName: String
}
