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
    @State private var finishedSummary: WorkoutSummary?
    @State private var showsStartOverlay = false

    var body: some View {
        let state = session.state
        let exercises = day.orderedExercises
        let items = exercises.map(\.progress)
        let currentIndex = WorkoutLogic.currentIndex(in: items, currentID: state?.currentExerciseID)
        let isDayComplete = WorkoutLogic.isDayComplete(items)
        let isPaused = state?.pausedAt != nil

        VStack(spacing: 0) {
            GradientHeader {
                VStack(alignment: .leading, spacing: 10) {
                    HeaderTitle(caption: isPaused ? "ACTIVE WORKOUT · PAUSED" : "ACTIVE WORKOUT", title: day.name)
                    if let state {
                        WorkoutStatsHeader(
                            state: state,
                            completedSets: exercises.reduce(0) { $0 + $1.completedSets },
                            totalSets: exercises.reduce(0) { $0 + $1.targetSets }
                        )
                    }
                }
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
                    Button("Finish Workout") { showEndDialog(.finishDone) }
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
                .headerToolbarItem()
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Workout Options", systemImage: "ellipsis") {
                    Button("Edit Exercises", systemImage: "pencil") {
                        router.push(.workoutDay(day.uuid))
                    }
                    Divider()
                    // No destructive role here: its pink is unreadable on the orange header menu,
                    // and the confirmation alert already marks Abandon as destructive.
                    if isDayComplete {
                        Button("Finish Workout", systemImage: "flag.checkered") {
                            showEndDialog(.workoutComplete)
                        }
                    } else {
                        Button("Abandon Workout", systemImage: "xmark.circle") {
                            showEndDialog(.earlyEnd)
                        }
                    }
                }
                .headerToolbarItem()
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
        .alert(endDialog.title, isPresented: $isShowingEndDialog, presenting: endDialog) { dialog in
            Button("Cancel", role: .cancel) {}
            Button(dialog.confirmTitle, role: dialog == .earlyEnd ? .destructive : nil) {
                if dialog == .earlyEnd {
                    session.finish(day: day)
                    router.popToRoot()
                } else if let state = session.state {
                    // Celebrate first; the session is cleared when the lifter taps Done.
                    finishedSummary = WorkoutSummary(day: day, state: state)
                }
            }
        } message: { dialog in
            Text(dialog.message)
        }
        .fullScreenCover(item: $finishedSummary) { summary in
            WorkoutFinishedView(summary: summary) {
                finishedSummary = nil
                session.finish(day: day)
                router.popToRoot()
            }
        }
        .overlay {
            if showsStartOverlay {
                WorkoutStartOverlay(
                    dayName: day.name,
                    exerciseCount: exercises.count,
                    totalSets: exercises.reduce(0) { $0 + $1.targetSets }
                ) {
                    withAnimation(Motion.fade) { showsStartOverlay = false }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.08)))
            }
        }
        .onAppear {
            // Only greet a session that was just started, not one being returned to.
            if let startedAt = state?.startedAt, Date.now.timeIntervalSince(startedAt) < 2 {
                showsStartOverlay = true
            }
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
                exercise.setWeight(weight, forSet: exercise.currentSetNumber)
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

/// Strava-style live stats under the title: elapsed time, sets and overall progress.
private struct WorkoutStatsHeader: View {
    let state: SessionState
    let completedSets: Int
    let totalSets: Int

    var body: some View {
        let fraction = Double(completedSets) / Double(max(totalSets, 1))

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                TimelineView(.periodic(from: state.startedAt, by: 1)) { context in
                    StatItem(title: "TIME", value: Self.elapsedText(state: state, now: context.date), onHeader: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                StatItem(title: "SETS", value: "\(completedSets)/\(totalSets)", onHeader: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                StatItem(title: "DONE", value: fraction.formatted(.percent.precision(.fractionLength(0))), onHeader: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            GymProgressBar(value: fraction, tint: GymColor.onHeader, track: GymColor.headerTrack)
        }
    }

    /// Time spent working out, excluding paused time; freezes while paused.
    private static func elapsedText(state: SessionState, now: Date) -> String {
        let end = state.pausedAt ?? now
        let seconds = max(0, end.timeIntervalSince(state.startedAt) - state.pausedAccumulated)
        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(seconds).formatted(.time(pattern: pattern))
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
