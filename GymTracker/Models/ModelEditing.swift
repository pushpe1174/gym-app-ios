import Foundation
import SwiftData
import SwiftUI
import os

extension Split {
    @discardableResult
    func insertDay(
        named name: String,
        atPosition position: Int,
        restBetweenSetsSec: Int,
        restBetweenExercisesSec: Int,
        in context: ModelContext
    ) -> WorkoutDay {
        var ordered = orderedDays
        let index = min(max(position - 1, 0), ordered.count)
        let day = WorkoutDay(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            dayOrder: index,
            restBetweenSetsSec: restBetweenSetsSec,
            restBetweenExercisesSec: restBetweenExercisesSec
        )
        context.insert(day)
        day.split = self
        ordered.insert(day, at: index)
        for (order, item) in ordered.enumerated() where item.dayOrder != order {
            item.dayOrder = order
        }
        return day
    }

    func removeDay(_ day: WorkoutDay, in context: ModelContext) {
        let remaining = orderedDays.filter { $0.uuid != day.uuid }
        context.delete(day)
        for (order, item) in remaining.enumerated() where item.dayOrder != order {
            item.dayOrder = order
        }
    }
}

extension WorkoutDay {
    func addExercise(_ draft: ExerciseDraft.Output, in context: ModelContext) {
        let exercise = Exercise(
            name: draft.name,
            targetSets: draft.targetSets,
            targetReps: draft.targetReps,
            weight: draft.weight,
            unit: draft.unit,
            position: orderedExercises.count
        )
        context.insert(exercise)
        exercise.day = self
    }

    func removeExercise(_ exercise: Exercise, in context: ModelContext) {
        let remaining = orderedExercises.filter { $0.uuid != exercise.uuid }
        context.delete(exercise)
        for (position, item) in remaining.enumerated() where item.position != position {
            item.position = position
        }
    }

    func moveExercises(fromOffsets source: IndexSet, toOffset destination: Int) {
        var ordered = orderedExercises
        ordered.move(fromOffsets: source, toOffset: destination)
        for (position, item) in ordered.enumerated() where item.position != position {
            item.position = position
        }
    }

    func resetCompletedSets() {
        for exercise in exercises where exercise.completedSets != 0 {
            exercise.completedSets = 0
        }
    }

    var progressItems: [ExerciseProgress<UUID>] {
        orderedExercises.map(\.progress)
    }

    var totalTargetSets: Int {
        orderedExercises.reduce(0) { $0 + $1.targetSets }
    }
}

extension Exercise {
    func toggleSet(_ setNumber: Int) {
        completedSets = WorkoutLogic.completedSetsAfterTapping(
            set: setNumber,
            completed: completedSets,
            target: targetSets
        )
    }

    func apply(_ draft: ExerciseDraft.Output) {
        name = draft.name
        targetSets = draft.targetSets
        targetReps = draft.targetReps
        weight = draft.weight
        unit = draft.unit
        completedSets = min(max(completedSets, 0), draft.targetSets)
    }

    func setWeight(_ newWeight: Double) {
        guard newWeight.isFinite else { return }
        weight = max(0, newWeight)
    }
}

extension ModelContext {
    private static let logger = Logger(subsystem: "com.example.gymtracker", category: "Persistence")

    func saveChanges() {
        guard hasChanges else { return }
        do {
            try save()
        } catch {
            Self.logger.error("Saving failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
