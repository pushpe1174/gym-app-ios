import Foundation
import SwiftData

struct BackupPayload: Codable, Equatable {
    var version: Int
    var splits: [BackupSplit]
}

struct BackupSplit: Codable, Equatable {
    var name: String
    var createdAt: Int64
    var days: [BackupDay]
}

struct BackupDay: Codable, Equatable {
    var name: String
    var order: Int
    var restBetweenSetsSec: Int
    var restBetweenExercisesSec: Int
    var exercises: [BackupExercise]

    init(name: String, order: Int, restBetweenSetsSec: Int, restBetweenExercisesSec: Int, exercises: [BackupExercise]) {
        self.name = name
        self.order = order
        self.restBetweenSetsSec = restBetweenSetsSec
        self.restBetweenExercisesSec = restBetweenExercisesSec
        self.exercises = exercises
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0
        restBetweenSetsSec = try container.decodeIfPresent(Int.self, forKey: .restBetweenSetsSec)
            ?? WorkoutLogic.defaultRestBetweenSetsSeconds
        restBetweenExercisesSec = try container.decodeIfPresent(Int.self, forKey: .restBetweenExercisesSec)
            ?? WorkoutLogic.defaultRestBetweenExercisesSeconds
        exercises = try container.decodeIfPresent([BackupExercise].self, forKey: .exercises) ?? []
    }
}

struct BackupExercise: Codable, Equatable {
    var name: String
    var targetSets: Int
    var targetReps: String
    var weight: Double
    /// Per-set loads; nil or empty when every set uses `weight`. Older backups omit it.
    var setWeights: [Double]?
    var unit: WeightUnit
    var completedSets: Int

    init(
        name: String,
        targetSets: Int,
        targetReps: String,
        weight: Double,
        setWeights: [Double]? = nil,
        unit: WeightUnit,
        completedSets: Int
    ) {
        self.name = name
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.weight = weight
        self.setWeights = setWeights
        self.unit = unit
        self.completedSets = completedSets
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        targetSets = try container.decode(Int.self, forKey: .targetSets)
        targetReps = try container.decodeIfPresent(String.self, forKey: .targetReps) ?? ""
        weight = try container.decodeIfPresent(Double.self, forKey: .weight) ?? 0
        setWeights = try container.decodeIfPresent([Double].self, forKey: .setWeights)
        let rawUnit = try container.decodeIfPresent(String.self, forKey: .unit) ?? WeightUnit.kg.rawValue
        unit = WeightUnit(rawValue: rawUnit.uppercased()) ?? .kg
        completedSets = try container.decodeIfPresent(Int.self, forKey: .completedSets) ?? 0
    }
}

enum BackupError: LocalizedError, Equatable {
    case notJSONObject
    case missingVersion
    case unsupportedVersion(Int)
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .notJSONObject: "Backup JSON must be an object."
        case .missingVersion: "Backup JSON is missing a numeric 'version' field."
        case .unsupportedVersion(let version):
            version > Backup.currentVersion
                ? "Backup version \(version) is newer than this app supports (\(Backup.currentVersion))."
                : "Unsupported backup version: \(version)."
        case .invalid(let message): message
        }
    }
}

enum Backup {
    static let currentVersion = 2

    struct RestoreSummary: Equatable {
        let splitCount: Int
        let dayCount: Int
        let exerciseCount: Int
    }

    static func payload(from splits: [Split]) -> BackupPayload {
        let sortedSplits = splits.filter { !$0.isDeleted }.sorted { $0.createdAt < $1.createdAt }
        return BackupPayload(
            version: currentVersion,
            splits: sortedSplits.map { split in
                BackupSplit(
                    name: split.name,
                    createdAt: Int64((split.createdAt.timeIntervalSince1970 * 1000).rounded()),
                    days: split.orderedDays.map { day in
                        BackupDay(
                            name: day.name,
                            order: day.dayOrder,
                            restBetweenSetsSec: day.restBetweenSetsSec,
                            restBetweenExercisesSec: day.restBetweenExercisesSec,
                            exercises: day.orderedExercises.map { exercise in
                                BackupExercise(
                                    name: exercise.name,
                                    targetSets: exercise.targetSets,
                                    targetReps: exercise.targetReps,
                                    weight: exercise.weight,
                                    setWeights: exercise.setWeights.isEmpty ? nil : exercise.setWeights,
                                    unit: exercise.unit,
                                    completedSets: exercise.completedSets
                                )
                            }
                        )
                    }
                )
            }
        )
    }

    static func exportJSON(from splits: [Split]) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        let data = try encoder.encode(payload(from: splits))
        return String(decoding: data, as: UTF8.self)
    }

    static func parse(_ text: String) throws -> BackupPayload {
        guard let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BackupError.notJSONObject
        }
        guard let number = root["version"] as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue == number.doubleValue.rounded() else {
            throw BackupError.missingVersion
        }
        let version = number.intValue
        guard (1...currentVersion).contains(version) else {
            throw BackupError.unsupportedVersion(version)
        }

        let migrated = try migrateImport(root, from: version)
        let migratedData = try JSONSerialization.data(withJSONObject: migrated)
        let payload: BackupPayload
        do {
            payload = try JSONDecoder().decode(BackupPayload.self, from: migratedData)
        } catch {
            throw BackupError.invalid("The clipboard doesn't contain a valid Shredz backup.")
        }
        try validate(payload)
        return payload
    }

    static func migrateImport(_ json: [String: Any], from version: Int) throws -> [String: Any] {
        switch version {
        case 1:
            var upgraded = json
            upgraded["version"] = currentVersion
            return upgraded
        case currentVersion:
            return json
        default:
            throw BackupError.unsupportedVersion(version)
        }
    }

    static func validate(_ payload: BackupPayload) throws {
        for (splitIndex, split) in payload.splits.enumerated() {
            if split.name.trimmed.isEmpty {
                throw BackupError.invalid("Split at index \(splitIndex) has a blank name.")
            }
            for (dayIndex, day) in split.days.enumerated() {
                if day.name.trimmed.isEmpty {
                    throw BackupError.invalid("Day at index \(dayIndex) in split '\(split.name)' has a blank name.")
                }
                for (exerciseIndex, exercise) in day.exercises.enumerated() {
                    if exercise.name.trimmed.isEmpty {
                        throw BackupError.invalid("Exercise at index \(exerciseIndex) in day '\(day.name)' has a blank name.")
                    }
                    if exercise.targetSets < 1 {
                        throw BackupError.invalid("Exercise '\(exercise.name)' must have at least 1 target set.")
                    }
                    if !exercise.weight.isFinite || exercise.weight < 0 {
                        throw BackupError.invalid("Exercise '\(exercise.name)' has an invalid weight.")
                    }
                    if let setWeights = exercise.setWeights, setWeights.contains(where: { !$0.isFinite || $0 < 0 }) {
                        throw BackupError.invalid("Exercise '\(exercise.name)' has an invalid set weight.")
                    }
                }
            }
        }
    }

    @discardableResult
    static func restore(_ payload: BackupPayload, into context: ModelContext) throws -> (summary: RestoreSummary, oldestSplitID: UUID?) {
        var dayCount = 0
        var exerciseCount = 0
        var restored: [Split] = []

        try context.transaction {
            for split in try context.fetch(FetchDescriptor<Split>()) {
                context.delete(split)
            }
            for backupSplit in payload.splits {
                let split = Split(
                    name: backupSplit.name.trimmed,
                    createdAt: Date(timeIntervalSince1970: TimeInterval(backupSplit.createdAt) / 1000)
                )
                context.insert(split)
                restored.append(split)

                let sortedDays = backupSplit.days.enumerated()
                    .sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }
                    .map(\.element)
                for (dayOrder, backupDay) in sortedDays.enumerated() {
                    let day = WorkoutDay(
                        name: backupDay.name.trimmed,
                        dayOrder: dayOrder,
                        restBetweenSetsSec: backupDay.restBetweenSetsSec,
                        restBetweenExercisesSec: backupDay.restBetweenExercisesSec
                    )
                    context.insert(day)
                    day.split = split
                    dayCount += 1

                    for (position, backupExercise) in backupDay.exercises.enumerated() {
                        let exercise = Exercise(
                            name: backupExercise.name.trimmed,
                            targetSets: backupExercise.targetSets,
                            targetReps: backupExercise.targetReps.trimmed,
                            weight: backupExercise.weight,
                            setWeights: backupExercise.setWeights ?? [],
                            unit: backupExercise.unit,
                            completedSets: backupExercise.completedSets,
                            position: position
                        )
                        context.insert(exercise)
                        exercise.day = day
                        exerciseCount += 1
                    }
                }
            }
        }

        let oldest = restored.min { $0.createdAt < $1.createdAt }
        return (
            RestoreSummary(splitCount: payload.splits.count, dayCount: dayCount, exerciseCount: exerciseCount),
            oldest?.uuid
        )
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
