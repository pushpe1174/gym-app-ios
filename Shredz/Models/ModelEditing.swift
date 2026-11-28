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
            setWeights: draft.setWeights,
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
        unit = draft.unit
        completedSets = min(max(completedSets, 0), draft.targetSets)
        setLoads(Exercise.normalizedLoads(draft.setWeights, fallback: draft.weight, sets: draft.targetSets))
    }

    /// The set the lifter is on now (1-based), or the last set once all are done.
    var currentSetNumber: Int {
        min(completedSets + 1, max(targetSets, 1))
    }

    /// Load for a 1-based set. Sets beyond the stored list reuse the last stored load.
    func weight(forSet setNumber: Int) -> Double {
        guard let last = setWeights.last else { return weight }
        let index = setNumber - 1
        return setWeights.indices.contains(index) ? setWeights[index] : last
    }

    /// One load per target set.
    var loadsPerSet: [Double] {
        (1...max(targetSets, 1)).map { weight(forSet: $0) }
    }

    var hasVaryingWeights: Bool {
        Set(loadsPerSet).count > 1
    }

    func setWeight(_ newWeight: Double, forSet setNumber: Int) {
        guard newWeight.isFinite else { return }
        var loads = loadsPerSet
        let index = setNumber - 1
        guard loads.indices.contains(index) else { return }
        loads[index] = max(0, newWeight)
        setLoads(loads)
    }

    /// Stores loads compactly: uniform loads collapse into `weight` with no per-set list.
    func setLoads(_ loads: [Double]) {
        let first = loads.first ?? 0
        weight = first
        setWeights = loads.allSatisfy({ $0 == first }) ? [] : loads
    }

    /// Pads or trims `loads` to `sets` entries, repeating the last load (or `fallback`) for new sets.
    static func normalizedLoads(_ loads: [Double], fallback: Double, sets: Int) -> [Double] {
        let clean = loads.map { $0.isFinite ? max(0, $0) : 0 }
        let count = max(sets, 1)
        guard let last = clean.last else { return Array(repeating: max(0, fallback), count: count) }
        return Array(clean.prefix(count)) + Array(repeating: last, count: max(0, count - clean.count))
    }
}

extension ModelContext {
    private static let logger = Logger(subsystem: "com.pushpe1174.shredz", category: "Persistence")

    func saveChanges() {
        guard hasChanges else { return }
        do {
            try save()
        } catch {
            Self.logger.error("Saving failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
