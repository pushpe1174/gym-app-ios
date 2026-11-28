#if DEBUG
import SwiftData
import SwiftUI

// TEST ONLY — delete this file and scripts/load-sample-data.sh when no longer needed.
//
// Launch arguments (Debug builds only):
//   -seedSampleData          Replaces all data with sample splits, workouts and exercises.
//   -openScreen <screen>     Opens a screen after launch: home, day, workout, rest, settings,
//                            addWorkout, addExercise.

enum DebugSampleData {
    private struct SampleExercise {
        let name: String
        let sets: Int
        let reps: String
        let weight: Double
    }

    private struct SampleDay {
        let name: String
        let exercises: [SampleExercise]
    }

    private static let pushPullLegs: [SampleDay] = [
        SampleDay(name: "Push", exercises: [
            SampleExercise(name: "Bench Press", sets: 4, reps: "6-8", weight: 80),
            SampleExercise(name: "Overhead Press", sets: 3, reps: "8-10", weight: 45),
            SampleExercise(name: "Incline Dumbbell Press", sets: 3, reps: "10-12", weight: 28),
            SampleExercise(name: "Lateral Raise", sets: 4, reps: "12-15", weight: 10),
            SampleExercise(name: "Tricep Pushdown", sets: 3, reps: "10-12", weight: 32.5),
        ]),
        SampleDay(name: "Pull", exercises: [
            SampleExercise(name: "Deadlift", sets: 3, reps: "4-6", weight: 140),
            SampleExercise(name: "Pull-up", sets: 4, reps: "6-10", weight: 0),
            SampleExercise(name: "Barbell Row", sets: 3, reps: "8-10", weight: 70),
            SampleExercise(name: "Face Pull", sets: 3, reps: "12-15", weight: 20),
            SampleExercise(name: "Hammer Curl", sets: 3, reps: "10-12", weight: 16),
        ]),
        SampleDay(name: "Legs", exercises: [
            SampleExercise(name: "Back Squat", sets: 4, reps: "5-8", weight: 110),
            SampleExercise(name: "Romanian Deadlift", sets: 3, reps: "8-10", weight: 90),
            SampleExercise(name: "Leg Press", sets: 3, reps: "10-12", weight: 180),
            SampleExercise(name: "Leg Curl", sets: 3, reps: "10-12", weight: 45),
            SampleExercise(name: "Standing Calf Raise", sets: 4, reps: "12-15", weight: 60),
        ]),
    ]

    private static let upperLower: [SampleDay] = [
        SampleDay(name: "Upper", exercises: [
            SampleExercise(name: "Bench Press", sets: 4, reps: "6-8", weight: 80),
            SampleExercise(name: "Barbell Row", sets: 4, reps: "6-8", weight: 70),
            SampleExercise(name: "Dumbbell Shoulder Press", sets: 3, reps: "8-10", weight: 24),
        ]),
        SampleDay(name: "Lower", exercises: [
            SampleExercise(name: "Back Squat", sets: 4, reps: "5-8", weight: 110),
            SampleExercise(name: "Leg Curl", sets: 3, reps: "10-12", weight: 45),
        ]),
    ]

    static var requestedScreen: String? {
        UserDefaults.standard.string(forKey: "openScreen")
    }

    static func applyLaunchArguments(context: ModelContext, session: WorkoutSession, router: Router) {
        let defaults = UserDefaults.standard
        if ProcessInfo.processInfo.arguments.contains("-seedSampleData") {
            seed(into: context, session: session)
        }
        guard let screen = defaults.string(forKey: "openScreen") else { return }

        let push = (try? context.fetch(FetchDescriptor<WorkoutDay>()))?
            .filter { $0.split?.name == "Push Pull Legs" }
            .min { $0.dayOrder < $1.dayOrder }

        switch screen {
        case "day", "addExercise":
            if let push { router.path = [.workoutDay(push.uuid)] }
        case "workout", "rest":
            guard let push else { return }
            session.end()
            push.resetCompletedSets()
            session.start(day: push)
            let first = push.orderedExercises[0]
            let setsToTick = screen == "rest" ? first.targetSets : 2
            for set in 1...setsToTick {
                session.toggleSet(set, of: first, in: push)
            }
            router.showActiveWorkout()
        case "settings":
            router.path = [.settings]
        default:
            router.popToRoot()
        }
    }

    private static func seed(into context: ModelContext, session: WorkoutSession) {
        session.end()
        try? context.delete(model: Split.self)

        let splits = [
            ("Push Pull Legs", pushPullLegs, Date.now.addingTimeInterval(-60)),
            ("Upper Lower", upperLower, Date.now),
        ]
        for (name, days, createdAt) in splits {
            let split = Split(name: name, createdAt: createdAt)
            context.insert(split)
            for (order, sample) in days.enumerated() {
                let day = WorkoutDay(name: sample.name, dayOrder: order, restBetweenSetsSec: 90, restBetweenExercisesSec: 120)
                context.insert(day)
                day.split = split
                for (position, exercise) in sample.exercises.enumerated() {
                    let model = Exercise(
                        name: exercise.name,
                        targetSets: exercise.sets,
                        targetReps: exercise.reps,
                        weight: exercise.weight,
                        unit: .kg,
                        position: position
                    )
                    context.insert(model)
                    model.day = day
                }
            }
        }
        context.saveChanges()
        UserDefaults.standard.removeObject(forKey: StorageKey.activeSplitID)
        UserDefaults.standard.removeObject(forKey: StorageKey.selectedDayID)
    }
}
#endif
