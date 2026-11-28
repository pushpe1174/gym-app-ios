import Foundation

struct ExerciseDraft: Equatable {
    static let defaultSets = 3
    static let defaultMinReps = "8"
    static let defaultMaxReps = "12"
    static let maxRepDigits = 3
    static let repPresets: [RepPreset] = [
        RepPreset(min: "6", max: "10"),
        RepPreset(min: "8", max: "12"),
        RepPreset(min: "12", max: "15"),
        RepPreset(min: "12", max: "20"),
    ]

    struct RepPreset: Identifiable, Equatable {
        let min: String
        let max: String
        var id: String { label }
        var label: String { "\(min)-\(max)" }
    }

    struct Output: Equatable {
        let name: String
        let targetSets: Int
        let targetReps: String
        let weight: Double
        /// Per-set loads; empty when every set uses `weight`.
        let setWeights: [Double]
        let unit: WeightUnit
    }

    var name = ""
    var sets = defaultSets
    var minReps = defaultMinReps
    var maxReps = defaultMaxReps
    var weight = 0.0
    var variesBySet = false
    var setWeights: [Double] = []
    var unit = WeightUnit.kg

    init() {}

    init(editing exercise: Exercise) {
        let (min, max) = Self.parseRepsRange(exercise.targetReps)
        name = exercise.name
        sets = Swift.min(Swift.max(exercise.targetSets, WorkoutLogic.minSets), WorkoutLogic.maxSets)
        minReps = min
        maxReps = max
        weight = Swift.max(0, exercise.weight)
        variesBySet = exercise.hasVaryingWeights
        setWeights = Exercise.normalizedLoads(exercise.loadsPerSet, fallback: exercise.weight, sets: sets)
        unit = exercise.unit
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var nameError: String? {
        trimmedName.isEmpty ? "Exercise name is required" : nil
    }

    var repsError: String? {
        let minText = minReps.trimmingCharacters(in: .whitespaces)
        let maxText = maxReps.trimmingCharacters(in: .whitespaces)
        if minText.isEmpty || maxText.isEmpty { return "Enter min and max reps" }
        guard let min = Int(minText), let max = Int(maxText), min > 0, max > 0 else {
            return "Reps must be positive numbers"
        }
        if min > max { return "Min reps cannot exceed max reps" }
        return nil
    }

    var isValid: Bool {
        nameError == nil
            && repsError == nil
            && (WorkoutLogic.minSets...WorkoutLogic.maxSets).contains(sets)
            && weight.isFinite && weight >= 0
            && (!variesBySet || setWeights.allSatisfy { $0.isFinite && $0 >= 0 })
    }

    var output: Output? {
        guard isValid, let min = Int(minReps), let max = Int(maxReps) else { return nil }
        let loads = variesBySet ? Exercise.normalizedLoads(setWeights, fallback: weight, sets: sets) : []
        return Output(
            name: trimmedName,
            targetSets: sets,
            targetReps: min == max ? "\(min)" : "\(min)-\(max)",
            weight: loads.first ?? weight,
            setWeights: loads,
            unit: unit
        )
    }

    func isSelected(_ preset: RepPreset) -> Bool {
        minReps.trimmingCharacters(in: .whitespaces) == preset.min
            && maxReps.trimmingCharacters(in: .whitespaces) == preset.max
    }

    static func sanitizeRepDigits(_ raw: String) -> String {
        String(raw.filter(\.isNumber).prefix(maxRepDigits))
    }

    static func parseRepsRange(_ raw: String) -> (String, String) {
        let numbers = raw
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
            .filter { $0 > 0 }
        switch numbers.count {
        case 0:
            return ("", "")
        case 1:
            return ("\(numbers[0])", "\(numbers[0])")
        default:
            return numbers[0] <= numbers[1]
                ? ("\(numbers[0])", "\(numbers[1])")
                : ("\(numbers[0])", "\(numbers[0])")
        }
    }
}
