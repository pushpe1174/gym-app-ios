import Foundation
import SwiftData

enum WeightUnit: String, Codable, CaseIterable, Identifiable {
    case kg = "KG"
    case lbs = "LBS"

    var id: String { rawValue }

    var label: String { rawValue.lowercased() }
}

@Model
final class Split {
    @Attribute(.unique) var uuid: UUID
    var name: String
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \WorkoutDay.split)
    var days: [WorkoutDay] = []

    init(name: String, createdAt: Date = .now) {
        self.uuid = UUID()
        self.name = name
        self.createdAt = createdAt
    }

    var orderedDays: [WorkoutDay] {
        days.filter { !$0.isDeleted }.sorted { $0.dayOrder < $1.dayOrder }
    }
}

@Model
final class WorkoutDay {
    @Attribute(.unique) var uuid: UUID
    var name: String
    var dayOrder: Int
    var restBetweenSetsSec: Int
    var restBetweenExercisesSec: Int
    var split: Split?

    @Relationship(deleteRule: .cascade, inverse: \Exercise.day)
    var exercises: [Exercise] = []

    init(
        name: String,
        dayOrder: Int,
        restBetweenSetsSec: Int = WorkoutLogic.defaultRestBetweenSetsSeconds,
        restBetweenExercisesSec: Int = WorkoutLogic.defaultRestBetweenExercisesSeconds
    ) {
        self.uuid = UUID()
        self.name = name
        self.dayOrder = dayOrder
        self.restBetweenSetsSec = WorkoutLogic.clampRest(restBetweenSetsSec)
        self.restBetweenExercisesSec = WorkoutLogic.clampRest(restBetweenExercisesSec)
    }

    var orderedExercises: [Exercise] {
        exercises.filter { !$0.isDeleted }.sorted { $0.position < $1.position }
    }
}

@Model
final class Exercise {
    @Attribute(.unique) var uuid: UUID
    var name: String
    var targetSets: Int
    var targetReps: String
    /// Default load, and the load for set 1.
    var weight: Double
    /// Optional per-set loads (index 0 = set 1). Empty means every set uses `weight`.
    var setWeights: [Double] = []
    var unit: WeightUnit
    var completedSets: Int
    var position: Int
    var day: WorkoutDay?

    init(
        name: String,
        targetSets: Int,
        targetReps: String,
        weight: Double,
        setWeights: [Double] = [],
        unit: WeightUnit,
        completedSets: Int = 0,
        position: Int
    ) {
        self.uuid = UUID()
        self.name = name
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.weight = weight
        self.unit = unit
        self.completedSets = min(max(completedSets, 0), targetSets)
        self.position = position
        setLoads(Exercise.normalizedLoads(setWeights, fallback: weight, sets: targetSets))
    }

    var progress: ExerciseProgress<UUID> {
        ExerciseProgress(id: uuid, completedSets: completedSets, targetSets: targetSets)
    }
}
