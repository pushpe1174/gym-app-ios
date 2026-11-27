import SwiftData
import SwiftUI

struct ActiveWorkoutView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(Router.self) private var router

    var body: some View {
        if let dayID = session.state?.dayID {
            ActiveWorkoutLoader(dayID: dayID)
        } else {
            Color.clear
                .task { router.popToRoot() }
        }
    }
}

private struct ActiveWorkoutLoader: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(Router.self) private var router
    @Query private var days: [WorkoutDay]

    init(dayID: UUID) {
        _days = Query(filter: #Predicate<WorkoutDay> { $0.uuid == dayID })
    }

    var body: some View {
        if let day = days.first, !day.isDeleted {
            ActiveWorkoutContent(day: day)
        } else {
            Color.clear
                .task {
                    session.end()
                    router.popToRoot()
                }
        }
    }
}

private struct RestTimerKey: Equatable {
    let endsAt: Date?
    let isPaused: Bool
}

private struct ActiveWorkoutContent: View {
    let day: WorkoutDay

    @Environment(\.modelContext) private var context
    @Environment(WorkoutSession.self) private var session
    @Environment(Router.self) private var router
    @State private var endDialog: EndWorkoutDialog = .earlyEnd
    @State private var isShowingEndDialog = false
    @State private var editingExercise: Exercise?
    @State private var exercisePendingDeletion: Exercise?
    @State private var isConfirmingDeletion = false
    @State private var restFinishedCount = 0

    var body: some View {
        let state = session.state
        let exercises = day.orderedExercises
        let items = exercises.map(\.progress)
        let currentIndex = WorkoutLogic.currentIndex(in: items, currentID: state?.currentExerciseID)
        let isDayComplete = WorkoutLogic.isDayComplete(items)
        let isPaused = state?.pausedAt != nil

        VStack(spacing: 0) {
            GradientHeader {
                HeaderTitle(caption: isPaused ? "ACTIVE WORKOUT · PAUSED" : "ACTIVE WORKOUT", title: day.name)
            }

            if let state, let currentIndex {
                WorkoutQueue(
                    exercises: exercises,
                    items: items,
                    currentIndex: currentIndex,
                    state: state,
                    isDayComplete: isDayComplete,
                    restBetweenSetsSec: WorkoutLogic.clampRest(day.restBetweenSetsSec),
                    actions: actions
                )
            } else {
                ContentUnavailableView {
                    Label("No Exercises", systemImage: "figure.strengthtraining.traditional")
                } description: {
                    Text("This workout has no exercises left.")
                } actions: {
                    Button("Finish Workout") { showEndDialog(.earlyEnd) }
                        .primaryActionStyle()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(GymColor.screenBg)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill") {
                    session.togglePause()
                }
                .contentTransition(.symbolEffect(.replace))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Workout Options", systemImage: "ellipsis") {
                    Button("Edit Exercises", systemImage: "pencil") {
                        router.push(.workoutDay(day.uuid))
                    }
                    Divider()
                    Button("End Workout", systemImage: "flag.checkered", role: .destructive) {
                        showEndDialog(isDayComplete ? .workoutComplete : .earlyEnd)
                    }
                }
            }
        }
        .headerNavigationStyle()
        .task(id: RestTimerKey(endsAt: state?.restEndsAt, isPaused: isPaused)) {
            guard let endsAt = state?.restEndsAt, !isPaused else { return }
            let delay = endsAt.timeIntervalSinceNow
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
            }
            restFinishedCount += 1
            session.restDidFinish(endingAt: endsAt)
        }
        .sensoryFeedback(.success, trigger: restFinishedCount)
        .modifier(AutoCompletePrompt(
            isDayComplete: isDayComplete,
            onPrompt: { showEndDialog(.workoutComplete) },
            onIncomplete: {
                if endDialog == .workoutComplete { isShowingEndDialog = false }
            }
        ))
        .alert(endDialog.title, isPresented: $isShowingEndDialog, presenting: endDialog) { _ in
            Button("Cancel", role: .cancel) {}
            Button("Finish Workout") {
                session.finish(day: day)
                router.popToRoot()
            }
        } message: { dialog in
            Text(dialog.message)
        }
        .sheet(item: $editingExercise) { exercise in
            ExerciseSheet(dayName: day.name, exercise: exercise) { output in
                exercise.apply(output)
                context.saveChanges()
            }
        }
        .confirmationDialog(
            "Delete \(exercisePendingDeletion?.name ?? "exercise")?",
            isPresented: $isConfirmingDeletion,
            titleVisibility: .visible,
            presenting: exercisePendingDeletion
        ) { exercise in
            Button("Delete Exercise", role: .destructive) {
                session.exerciseWillBeDeleted(exercise.uuid)
                day.removeExercise(exercise, in: context)
                context.saveChanges()
            }
        } message: { _ in
            Text("It will be removed from \(day.name).")
        }
    }

    private var actions: WorkoutQueue.Actions {
        WorkoutQueue.Actions(
            toggleSet: { setNumber, exercise in
                session.toggleSet(setNumber, of: exercise, in: day)
            },
            setWeight: { weight, exercise in
                exercise.setWeight(weight)
                context.saveChanges()
            },
            toggleRestTimer: { session.toggleRestTimer(in: day) },
            skipBetweenExerciseRest: { session.skipBetweenExerciseRest() },
            select: { session.selectExercise($0.uuid) },
            edit: { editingExercise = $0 },
            delete: { exercise in
                exercisePendingDeletion = exercise
                isConfirmingDeletion = true
            },
            finish: { showEndDialog(.finishDone) }
        )
    }

    private func showEndDialog(_ dialog: EndWorkoutDialog) {
        guard !isShowingEndDialog else { return }
        endDialog = dialog
        isShowingEndDialog = true
    }
}

private struct AutoCompletePrompt: ViewModifier {
    let isDayComplete: Bool
    let onPrompt: () -> Void
    let onIncomplete: () -> Void

    @State private var hasPrompted: Bool?
    @State private var isPending = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                if hasPrompted == nil { hasPrompted = isDayComplete }
            }
            .onChange(of: isDayComplete) { _, isComplete in
                if isComplete {
                    if hasPrompted != true {
                        hasPrompted = true
                        isPending = true
                    }
                } else {
                    hasPrompted = false
                    isPending = false
                    onIncomplete()
                }
            }
            .task(id: isPending) {
                guard isPending else { return }
                try? await Task.sleep(for: WorkoutLogic.autoCompletePromptDelay)
                guard !Task.isCancelled else { return }
                isPending = false
                onPrompt()
            }
            .sensoryFeedback(.success, trigger: hasPrompted) { old, new in old == false && new == true }
    }
}
