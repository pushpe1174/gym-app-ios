import AppIntents

// Buttons in the Live Activity. The system always runs a LiveActivityIntent in the app's
// process, so the widget extension only needs the type, not the implementation.

nonisolated struct CompleteSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Set Done"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await WorkoutLiveActivity.completeCurrentSet()
        #endif
        return .result()
    }
}

nonisolated struct FinishWorkoutIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Finish Workout"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await WorkoutLiveActivity.finishWorkout()
        #endif
        return .result()
    }
}

nonisolated struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Rest"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await WorkoutLiveActivity.skipRest()
        #endif
        return .result()
    }
}
