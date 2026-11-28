import Foundation

struct ExerciseProgress<ID: Hashable>: Equatable {
    let id: ID
    let completedSets: Int
    let targetSets: Int

    var isComplete: Bool { completedSets >= targetSets }
}

struct TickOutcome<ID: Hashable>: Equatable {
    var currentID: ID?
    var betweenExerciseRestTargetID: ID?
    var restSeconds: Int?
}

enum WorkoutLogic {
    static let minRestSeconds = 15
    static let maxRestSeconds = 600
    static let restStepSeconds = 15
    static let defaultRestBetweenSetsSeconds = 120
    static let defaultRestBetweenExercisesSeconds = 180
    static let minSets = 1
    static let maxSets = 20
    static let autoCompletePromptDelay: Duration = .milliseconds(600)

    static func clampRest(_ seconds: Int) -> Int {
        let clamped = min(max(seconds, minRestSeconds), maxRestSeconds)
        return minRestSeconds + (clamped - minRestSeconds) / restStepSeconds * restStepSeconds
    }

    static func remainingRestSeconds(restEndsAt: Date?, pausedAt: Date?, now: Date) -> Int {
        guard let restEndsAt else { return 0 }
        let remaining = restEndsAt.timeIntervalSince(pausedAt ?? now)
        return remaining > 0 ? Int(remaining.rounded(.up)) : 0
    }

    static func completedSetsAfterTapping(set setNumber: Int, completed: Int, target: Int) -> Int {
        let next: Int
        if setNumber > completed {
            next = setNumber
        } else if setNumber == completed {
            next = setNumber - 1
        } else {
            next = completed
        }
        return min(max(next, 0), target)
    }

    static func isDayComplete<ID>(_ items: [ExerciseProgress<ID>]) -> Bool {
        !items.isEmpty && items.allSatisfy(\.isComplete)
    }

    static func currentIndex<ID>(in items: [ExerciseProgress<ID>], currentID: ID?) -> Int? {
        guard !items.isEmpty else { return nil }
        if let currentID, let index = items.firstIndex(where: { $0.id == currentID }) {
            return index
        }
        return items.firstIndex(where: { !$0.isComplete }) ?? items.count - 1
    }

    static func wrappedIndices(after index: Int, count: Int) -> [Int] {
        guard (0..<count).contains(index) else { return [] }
        return Array((index + 1)..<count) + Array(0..<index)
    }

    static func upNextIndices<ID>(_ items: [ExerciseProgress<ID>], currentIndex: Int) -> [Int] {
        wrappedIndices(after: currentIndex, count: items.count).filter { !items[$0].isComplete }
    }

    static func completedOtherIndices<ID>(_ items: [ExerciseProgress<ID>], currentIndex: Int) -> [Int] {
        items.indices.filter { $0 != currentIndex && items[$0].isComplete }
    }

    static func nextIncompleteID<ID>(after id: ID, in items: [ExerciseProgress<ID>]) -> ID? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        return wrappedIndices(after: index, count: items.count)
            .first { !items[$0].isComplete }
            .map { items[$0].id }
    }

    static func tickOutcome<ID>(
        itemsAfterTick items: [ExerciseProgress<ID>],
        previousCurrentID: ID?,
        tickedID: ID,
        wasTicked: Bool,
        restBetweenSetsSeconds: Int,
        restBetweenExercisesSeconds: Int
    ) -> TickOutcome<ID> {
        guard !items.isEmpty else {
            return TickOutcome(currentID: nil, betweenExerciseRestTargetID: nil, restSeconds: nil)
        }
        guard wasTicked else {
            return TickOutcome(currentID: previousCurrentID, betweenExerciseRestTargetID: nil, restSeconds: nil)
        }

        let effectiveCurrentID = previousCurrentID ?? tickedID
        if isDayComplete(items) {
            return TickOutcome(currentID: effectiveCurrentID, betweenExerciseRestTargetID: nil, restSeconds: nil)
        }

        guard let ticked = items.first(where: { $0.id == tickedID }) else {
            return TickOutcome(
                currentID: previousCurrentID,
                betweenExerciseRestTargetID: nil,
                restSeconds: restBetweenSetsSeconds
            )
        }

        if effectiveCurrentID == tickedID && ticked.isComplete {
            if let nextID = nextIncompleteID(after: tickedID, in: items) {
                return TickOutcome(
                    currentID: tickedID,
                    betweenExerciseRestTargetID: nextID,
                    restSeconds: restBetweenExercisesSeconds
                )
            }
            return TickOutcome(currentID: tickedID, betweenExerciseRestTargetID: nil, restSeconds: restBetweenSetsSeconds)
        }

        return TickOutcome(currentID: previousCurrentID, betweenExerciseRestTargetID: nil, restSeconds: restBetweenSetsSeconds)
    }

    static func formatWeight(_ weight: Double) -> String {
        guard weight.isFinite else { return "0" }
        let rounded = (weight * 1000).rounded() / 1000
        if rounded == rounded.rounded(), abs(rounded) < 1e15 {
            return String(Int64(rounded))
        }
        return String(rounded)
    }

    static func parseWeight(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }

    static func splitDecimal(_ formatted: String) -> (integer: String, fraction: String) {
        guard let dot = formatted.firstIndex(of: ".") else { return (formatted, "") }
        return (String(formatted[..<dot]), String(formatted[dot...]))
    }

    static func formatMinutesSeconds(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    static func twoDigit(_ number: Int) -> String {
        String(format: "%02d", number)
    }

    static func exerciseSubtitle(targetSets: Int, targetReps: String) -> String {
        let sets = targetSets == 1 ? "1 set" : "\(targetSets) sets"
        return targetReps.trimmingCharacters(in: .whitespaces).isEmpty ? sets : "\(sets) · \(targetReps) reps"
    }

    static func daySummary(exerciseCount: Int, totalSets: Int) -> String {
        guard exerciseCount > 0 else { return "No exercises yet" }
        let exercises = exerciseCount == 1 ? "exercise" : "exercises"
        let sets = totalSets == 1 ? "set" : "sets"
        return "\(exerciseCount) \(exercises) · \(totalSets) \(sets)"
    }

    /// Picks an SF Symbol from the day's name so Push, Pull and Legs don't all share one icon.
    static func daySymbol(for name: String) -> String {
        let name = name.lowercased()
        if name.contains("push") || name.contains("chest") { return "figure.strengthtraining.traditional" }
        if name.contains("pull") || name.contains("back") { return "figure.rower" }
        if name.contains("leg") || name.contains("lower") { return "figure.strengthtraining.functional" }
        if name.contains("upper") || name.contains("arm") || name.contains("shoulder") { return "figure.arms.open" }
        if name.contains("full") { return "figure.cross.training" }
        return "dumbbell.fill"
    }

    static func remainingExercisesLabel(_ count: Int) -> String {
        count == 1 ? "1 exercise remaining" : "\(count) exercises remaining"
    }
}

enum EndWorkoutDialog: Identifiable, Equatable {
    case workoutComplete
    case earlyEnd
    case finishDone

    var id: Self { self }

    var title: String {
        switch self {
        case .workoutComplete: "Workout complete"
        case .earlyEnd: "Abandon workout?"
        case .finishDone: "Finish workout?"
        }
    }

    var message: String {
        switch self {
        case .workoutComplete: "All sets are done. Finish and clear this day's ticked sets?"
        case .earlyEnd: "Stops now and clears every ticked set, the rest timer and the Live Activity."
        case .finishDone: "This ends your session and clears this day's ticked sets."
        }
    }

    var confirmTitle: String {
        self == .earlyEnd ? "Abandon Workout" : "Finish Workout"
    }
}
