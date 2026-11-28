import SwiftUI

struct WorkoutQueue: View {
    struct Actions {
        let toggleSet: (Int, Exercise) -> Void
        let setWeight: (Double, Exercise) -> Void
        let toggleRestTimer: () -> Void
        let skipBetweenExerciseRest: () -> Void
        let select: (Exercise) -> Void
        let edit: (Exercise) -> Void
        let delete: (Exercise) -> Void
        let finish: () -> Void
    }

    let exercises: [Exercise]
    let items: [ExerciseProgress<UUID>]
    let currentIndex: Int
    let state: SessionState
    let isDayComplete: Bool
    let restBetweenSetsSec: Int
    let actions: Actions

    @State private var showsCompleted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = exercises[currentIndex]
        let betweenTarget = state.restEndsAt == nil
            ? nil
            : state.betweenExerciseRestTargetID.flatMap { id in exercises.first { $0.uuid == id } }
        let upNext = WorkoutLogic.upNextIndices(items, currentIndex: currentIndex)
        let completed = WorkoutLogic.completedOtherIndices(items, currentIndex: currentIndex)

        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.rowGap) {
                Group {
                    if let betweenTarget, let restEndsAt = state.restEndsAt {
                        SectionLabel(text: "REST BETWEEN EXERCISES")
                        BetweenExerciseRestCard(
                            completedName: current.name,
                            nextName: betweenTarget.name,
                            restEndsAt: restEndsAt,
                            pausedAt: state.pausedAt,
                            totalSeconds: state.restTotalSeconds,
                            onSkip: actions.skipBetweenExerciseRest
                        )
                    } else {
                        HStack {
                            SectionLabel(
                                text: "EXERCISE \(WorkoutLogic.twoDigit(currentIndex + 1)) / \(WorkoutLogic.twoDigit(exercises.count))"
                            )
                            Spacer()
                            // With nothing left up next, the toggle sits here instead of below the fold.
                            if !completed.isEmpty, isDayComplete || upNext.isEmpty {
                                CompletedToggle(count: completed.count, isExpanded: $showsCompleted)
                            }
                        }
                        CurrentExerciseCard(
                            exercise: current,
                            rest: RestDisplay(
                                endsAt: state.restEndsAt,
                                pausedAt: state.pausedAt,
                                totalSeconds: state.restTotalSeconds,
                                idleSeconds: restBetweenSetsSec
                            ),
                            actions: actions
                        )
                    }
                }
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

                if isDayComplete {
                    AllSetsDoneCard(onFinish: actions.finish)
                        .padding(.top, 14)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                } else if !upNext.isEmpty {
                    // The completed toggle shares this line so it never sits half-cut at the bottom edge.
                    HStack {
                        SectionLabel(text: "UP NEXT · \(upNext.count)")
                            .accessibilityLabel(WorkoutLogic.remainingExercisesLabel(upNext.count))
                        Spacer()
                        if !completed.isEmpty {
                            CompletedToggle(count: completed.count, isExpanded: $showsCompleted)
                        }
                    }
                    .padding(.top, 12)
                    ForEach(upNext.map { (exercises[$0], $0 + 1) }, id: \.0.uuid) { exercise, number in
                        QueueRow(exercise: exercise, number: number, isCompleted: false) {
                            actions.select(exercise)
                        }
                    }
                }

                if !completed.isEmpty {
                    if showsCompleted {
                        SectionLabel(text: "COMPLETED · \(completed.count)")
                            .padding(.top, 8)
                        ForEach(completed.map { (exercises[$0], $0 + 1) }, id: \.0.uuid) { exercise, number in
                            QueueRow(exercise: exercise, number: number, isCompleted: true) {
                                actions.select(exercise)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.screenEdge)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: current.uuid)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: betweenTarget?.uuid)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: upNext)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: showsCompleted)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: isDayComplete)
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

/// A compact chip that shows or hides the completed exercises.
private struct CompletedToggle: View {
    let count: Int
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                Text("\(count) done")
                    .contentTransition(.numericText())
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(GymColor.accentText)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(GymColor.accentSoft, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.95))
        .accessibilityLabel("Completed exercises, \(count)")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .sensoryFeedback(.selection, trigger: isExpanded)
    }
}

private struct QueueRow: View {
    let exercise: Exercise
    let number: Int
    let isCompleted: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(GymColor.accentText)
                        .frame(width: 36, height: 36)
                } else {
                    NumberBadge(number: number)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.headline)
                        .foregroundStyle(GymColor.textPrimary)
                        .lineLimit(2)
                    Text(WorkoutLogic.exerciseSubtitle(targetSets: exercise.targetSets, targetReps: exercise.targetReps))
                        .font(.subheadline)
                        .foregroundStyle(GymColor.textSecondary)
                        .lineLimit(1)
                    if !isCompleted && exercise.completedSets > 0 {
                        SetSegments(completed: exercise.completedSets, total: exercise.targetSets)
                            .padding(.top, 5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isCompleted && exercise.completedSets > 0 {
                    Text("\(exercise.completedSets)/\(exercise.targetSets)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(GymColor.accentText)
                }
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GymColor.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(minHeight: 56)
            .surfaceCard()
            .opacity(isCompleted ? 0.6 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHint("Makes this the current exercise")
    }
}

private struct AllSetsDoneCard: View {
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 40))
                .foregroundStyle(GymColor.accentText)
                .symbolEffect(.bounce, options: .nonRepeating)
            VStack(spacing: 4) {
                Text("All Sets Done")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(GymColor.textPrimary)
                Text("Finish to clear this day's ticked sets.")
                    .font(.subheadline)
                    .foregroundStyle(GymColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: onFinish) {
                FullWidthLabel(title: "Finish Workout", systemImage: "flag.checkered")
            }
            .primaryActionStyle()
            .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .surfaceCard(cornerRadius: 22)
    }
}
