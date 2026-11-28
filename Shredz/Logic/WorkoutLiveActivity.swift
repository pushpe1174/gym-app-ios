import ActivityKit
import Foundation
import SwiftData

/// Mirrors the active workout into a Live Activity (Lock Screen and Dynamic Island)
/// and performs the actions triggered by its buttons.
enum WorkoutLiveActivity {
    private typealias WorkoutActivity = Activity<WorkoutActivityAttributes>

    /// Serializes updates so they reach the system in the order they were made.
    private static var updateTask: Task<Void, Never>?

    static func sync(state: SessionState?, context: ModelContext?) {
        guard let state, let context, let day = fetchDay(state.dayID, in: context) else {
            endAll()
            return
        }

        let content = ActivityContent(
            state: contentState(for: state, day: day),
            staleDate: state.pausedAt == nil ? state.restEndsAt : nil
        )

        let existing = WorkoutActivity.activities.first { $0.attributes.dayID == day.uuid }
        if let existing {
            enqueue { await existing.update(content) }
        } else {
            endAll()
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            let attributes = WorkoutActivityAttributes(dayID: day.uuid, dayName: day.name)
            _ = try? WorkoutActivity.request(attributes: attributes, content: content)
        }
    }

    static func endAll() {
        let activities = WorkoutActivity.activities
        guard !activities.isEmpty else { return }
        enqueue {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: - Live Activity buttons

    static func completeCurrentSet() {
        let session = AppEnvironment.session
        guard let state = session.state, state.pausedAt == nil,
              let day = fetchDay(state.dayID, in: AppEnvironment.modelContainer.mainContext)
        else { return }

        // Tapping "Set done" after a between-exercise rest means the next exercise has begun.
        if state.betweenExerciseRestTargetID != nil {
            session.skipBetweenExerciseRest()
        }

        let ordered = day.orderedExercises
        guard let index = WorkoutLogic.currentIndex(
            in: ordered.map(\.progress),
            currentID: session.state?.currentExerciseID
        ) else { return }
        let exercise = ordered[index]
        guard !exercise.progress.isComplete else { return }
        session.toggleSet(exercise.completedSets + 1, of: exercise, in: day)
    }

    /// Same as Finish Workout in the app: clears the day's ticked sets and ends the session,
    /// which also ends this Live Activity.
    static func finishWorkout() {
        let session = AppEnvironment.session
        guard let state = session.state else { return }
        session.finish(day: fetchDay(state.dayID, in: AppEnvironment.modelContainer.mainContext))
    }

    static func skipRest() {
        let session = AppEnvironment.session
        guard let state = session.state else { return }
        if state.betweenExerciseRestTargetID != nil {
            session.skipBetweenExerciseRest()
        } else if let restEndsAt = state.restEndsAt {
            session.restDidFinish(endingAt: restEndsAt)
        }
    }

    // MARK: - Helpers

    private static func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = updateTask
        updateTask = Task {
            await previous?.value
            await operation()
        }
    }

    private static func fetchDay(_ dayID: UUID, in context: ModelContext) -> WorkoutDay? {
        let descriptor = FetchDescriptor<WorkoutDay>(predicate: #Predicate { $0.uuid == dayID })
        return try? context.fetch(descriptor).first
    }

    private static func contentState(
        for state: SessionState,
        day: WorkoutDay
    ) -> WorkoutActivityAttributes.ContentState {
        let ordered = day.orderedExercises
        let progress = ordered.map(\.progress)
        let focusID = state.betweenExerciseRestTargetID ?? state.currentExerciseID
        let exercise = WorkoutLogic.currentIndex(in: progress, currentID: focusID).map { ordered[$0] }

        let phase: WorkoutActivityAttributes.ContentState.Phase
        if WorkoutLogic.isDayComplete(progress) {
            phase = .complete
        } else if state.pausedAt != nil {
            phase = .paused
        } else if state.restEndsAt != nil {
            phase = .resting
        } else {
            phase = .working
        }

        var detail = ""
        if let exercise {
            let weight = "\(WorkoutLogic.formatWeight(exercise.weight(forSet: exercise.currentSetNumber))) \(exercise.unit.label)"
            let reps = exercise.targetReps.trimmingCharacters(in: .whitespaces)
            detail = reps.isEmpty ? weight : "\(weight) · \(reps) reps"
        }

        return WorkoutActivityAttributes.ContentState(
            phase: phase,
            exerciseName: exercise?.name ?? day.name,
            setNumber: exercise.map { min($0.completedSets + 1, $0.targetSets) } ?? 0,
            targetSets: exercise?.targetSets ?? 0,
            detail: detail,
            restEndsAt: state.restEndsAt,
            restTotalSeconds: state.restTotalSeconds,
            nextUp: state.restAlertText
        )
    }
}
