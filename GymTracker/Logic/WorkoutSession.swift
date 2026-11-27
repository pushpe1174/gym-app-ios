import Foundation
import Observation
import SwiftData

struct SessionState: Codable, Equatable {
    var dayID: UUID
    var startedAt: Date
    var pausedAt: Date?
    var pausedAccumulated: TimeInterval = 0
    var currentExerciseID: UUID?
    var restEndsAt: Date?
    var restTotalSeconds: Int
    var betweenExerciseRestTargetID: UUID?
    var restAlertText: String?
}

@Observable
final class WorkoutSession {
    private(set) var state: SessionState? {
        didSet {
            guard state != oldValue else { return }
            persist()
            RestNotifier.update(for: state)
            syncLiveActivity()
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storageKey = "workoutSession.v1"
    @ObservationIgnored private let modelContext: ModelContext?

    init(defaults: UserDefaults = .standard, modelContext: ModelContext? = nil) {
        self.defaults = defaults
        self.modelContext = modelContext
        if let data = defaults.data(forKey: storageKey) {
            state = try? JSONDecoder().decode(SessionState.self, from: data)
        }
        if state == nil {
            WorkoutLiveActivity.endAll()
        }
    }

    var isActive: Bool { state != nil }

    func start(day: WorkoutDay, now: Date = .now) {
        let ordered = day.orderedExercises
        let index = WorkoutLogic.currentIndex(in: ordered.map(\.progress), currentID: nil)
        state = SessionState(
            dayID: day.uuid,
            startedAt: now,
            currentExerciseID: index.map { ordered[$0].uuid },
            restTotalSeconds: WorkoutLogic.clampRest(day.restBetweenSetsSec)
        )
        RestNotifier.requestAuthorization()
    }

    func finish(day: WorkoutDay?) {
        if let day {
            day.resetCompletedSets()
            day.modelContext?.saveChanges()
        }
        state = nil
    }

    func end() {
        state = nil
    }

    func togglePause(now: Date = .now) {
        guard var current = state else { return }
        if let pausedAt = current.pausedAt {
            current.pausedAccumulated += max(0, now.timeIntervalSince(pausedAt))
            current.pausedAt = nil
            if let restEndsAt = current.restEndsAt {
                let remaining = restEndsAt.timeIntervalSince(pausedAt)
                if remaining > 0 {
                    current.restEndsAt = now.addingTimeInterval(remaining)
                } else {
                    Self.finishRest(&current)
                }
            }
        } else {
            current.pausedAt = now
        }
        state = current
    }

    func selectExercise(_ exerciseID: UUID) {
        guard var current = state else { return }
        current.currentExerciseID = exerciseID
        if current.betweenExerciseRestTargetID != nil {
            current.betweenExerciseRestTargetID = nil
            current.restEndsAt = nil
            current.restAlertText = nil
        }
        state = current
    }

    func toggleSet(_ setNumber: Int, of exercise: Exercise, in day: WorkoutDay, now: Date = .now) {
        let before = exercise.completedSets
        exercise.toggleSet(setNumber)
        day.modelContext?.saveChanges()

        guard var current = state, current.dayID == day.uuid else { return }
        let ordered = day.orderedExercises
        let outcome = WorkoutLogic.tickOutcome(
            itemsAfterTick: ordered.map(\.progress),
            previousCurrentID: current.currentExerciseID,
            tickedID: exercise.uuid,
            wasTicked: exercise.completedSets > before,
            restBetweenSetsSeconds: WorkoutLogic.clampRest(day.restBetweenSetsSec),
            restBetweenExercisesSeconds: WorkoutLogic.clampRest(day.restBetweenExercisesSec)
        )
        current.currentExerciseID = outcome.currentID
        current.betweenExerciseRestTargetID = outcome.betweenExerciseRestTargetID
        if let seconds = outcome.restSeconds {
            Self.startRest(&current, seconds: seconds, now: now, exercises: ordered)
        } else {
            current.restEndsAt = nil
            current.restAlertText = nil
        }
        let sessionChanged = state != current
        state = current
        // Set counts live on the exercise, so refresh the Live Activity even if the session didn't change.
        if !sessionChanged {
            syncLiveActivity()
        }
    }

    func toggleRestTimer(in day: WorkoutDay, now: Date = .now) {
        guard var current = state else { return }
        if current.betweenExerciseRestTargetID != nil {
            Self.finishRest(&current)
        } else if let restEndsAt = current.restEndsAt, restEndsAt > (current.pausedAt ?? now) {
            current.restEndsAt = nil
            current.restAlertText = nil
        } else {
            Self.startRest(
                &current,
                seconds: WorkoutLogic.clampRest(day.restBetweenSetsSec),
                now: now,
                exercises: day.orderedExercises
            )
        }
        state = current
    }

    func skipBetweenExerciseRest() {
        guard var current = state, current.betweenExerciseRestTargetID != nil else { return }
        Self.finishRest(&current)
        state = current
    }

    func restDidFinish(endingAt endDate: Date) {
        guard var current = state, current.restEndsAt == endDate, current.pausedAt == nil else { return }
        Self.finishRest(&current)
        state = current
    }

    func exerciseWillBeDeleted(_ exerciseID: UUID) {
        guard var current = state else { return }
        if current.currentExerciseID == exerciseID {
            current.currentExerciseID = nil
        }
        if current.betweenExerciseRestTargetID == exerciseID {
            current.betweenExerciseRestTargetID = nil
            current.restEndsAt = nil
            current.restAlertText = nil
        }
        state = current
    }

    func dayWillBeDeleted(_ dayID: UUID) {
        if state?.dayID == dayID {
            state = nil
        }
    }

    private static func startRest(_ state: inout SessionState, seconds: Int, now: Date, exercises: [Exercise]) {
        state.restEndsAt = (state.pausedAt ?? now).addingTimeInterval(TimeInterval(seconds))
        state.restTotalSeconds = seconds
        state.restAlertText = restAlertText(for: state, exercises: exercises)
    }

    private static func finishRest(_ state: inout SessionState) {
        if let targetID = state.betweenExerciseRestTargetID {
            state.currentExerciseID = targetID
            state.betweenExerciseRestTargetID = nil
        }
        state.restEndsAt = nil
        state.restAlertText = nil
    }

    private static func restAlertText(for state: SessionState, exercises: [Exercise]) -> String? {
        let nextID = state.betweenExerciseRestTargetID ?? state.currentExerciseID
        guard let next = exercises.first(where: { $0.uuid == nextID }) else { return nil }
        let setNumber = min(next.completedSets + 1, next.targetSets)
        return "Next: \(next.name), set \(setNumber)"
    }

    /// Restores the Live Activity for a workout that was in progress when the app last closed.
    func refreshLiveActivity() {
        syncLiveActivity()
    }

    private func syncLiveActivity() {
        WorkoutLiveActivity.sync(state: state, context: modelContext)
    }

    private func persist() {
        if let state, let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: storageKey)
        } else {
            defaults.removeObject(forKey: storageKey)
        }
    }
}
