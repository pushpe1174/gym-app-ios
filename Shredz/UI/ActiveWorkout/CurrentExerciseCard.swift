import SwiftUI

struct RestDisplay: Equatable {
    let endsAt: Date?
    let pausedAt: Date?
    let totalSeconds: Int
    let idleSeconds: Int

    var isRunning: Bool {
        endsAt.map { $0 > (pausedAt ?? .now) } ?? false
    }
}

struct CurrentExerciseCard: View {
    let exercise: Exercise
    let rest: RestDisplay
    let actions: WorkoutQueue.Actions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(GymColor.textPrimary)
                    Text(WorkoutLogic.exerciseSubtitle(targetSets: exercise.targetSets, targetReps: exercise.targetReps))
                        .font(.subheadline)
                        .foregroundStyle(GymColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Menu("Exercise Options", systemImage: "ellipsis") {
                    Button("Edit", systemImage: "pencil") { actions.edit(exercise) }
                    Button("Delete", systemImage: "trash", role: .destructive) { actions.delete(exercise) }
                }
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .foregroundStyle(GymColor.textPrimary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .padding(.top, -8)
                .padding(.trailing, -10)
            }

            let setNumber = exercise.currentSetNumber
            HStack {
                Text("Set \(setNumber) load")
                    .font(.subheadline)
                    .foregroundStyle(GymColor.textSecondary)
                    .contentTransition(.numericText())
                Spacer(minLength: 8)
                WeightStepper(weight: exercise.weight(forSet: setNumber), unit: exercise.unit) { newWeight in
                    actions.setWeight(newWeight, exercise)
                }
            }
            // Rolls the label and load digits over when the lifter moves on to the next set.
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: setNumber)

            SetGrid(
                completedSets: exercise.completedSets,
                targetSets: exercise.targetSets,
                // Only label boxes with their load when the load changes between sets.
                loads: exercise.hasVaryingWeights ? exercise.loadsPerSet : nil,
                currentSet: setNumber
            ) { setNumber in
                actions.toggleSet(setNumber, exercise)
            }

            // Once every set is ticked there's no next set to rest for, unless a rest is still running.
            if exercise.completedSets < exercise.targetSets || rest.isRunning {
                RestTimerRow(rest: rest, onTap: actions.toggleRestTimer)
            }
        }
        .padding(18)
        .surfaceCard(cornerRadius: 22)
    }
}

private struct SetGrid: View {
    let completedSets: Int
    let targetSets: Int
    let loads: [Double]?
    let currentSet: Int
    let onTap: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Sets stretch across the card, wrapping after five so boxes stay a comfortable size.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: min(max(targetSets, 1), 5))
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(1...max(targetSets, 1), id: \.self) { setNumber in
                VStack(spacing: 4) {
                    SetBox(setNumber: setNumber, isChecked: setNumber <= completedSets) {
                        onTap(setNumber)
                    }
                    if let loads, loads.indices.contains(setNumber - 1) {
                        let load = loads[setNumber - 1]
                        let isCurrent = setNumber == currentSet && completedSets < targetSets
                        Text(WorkoutLogic.formatWeight(load))
                            .font(.caption2.weight(isCurrent ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(isCurrent ? GymColor.accentText : GymColor.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .scaleEffect(isCurrent && !reduceMotion ? 1.12 : 1)
                            .contentTransition(.numericText(value: load))
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        // Highlights the next set's load and animates labels appearing when loads start to differ.
        .animation(Motion.spring(Motion.bouncy, reduceMotion: reduceMotion), value: currentSet)
        .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: loads)
    }
}

private struct SetBox: View {
    let setNumber: Int
    let isChecked: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(GymColor.setUnchecked)
                // The accent fill sweeps in from the leading edge like a loading bar;
                // with Reduce Motion it simply fades in instead.
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(GymColor.accent)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .scaleEffect(x: isChecked || reduceMotion ? 1 : 0, anchor: .leading)
                    }
                    .opacity(reduceMotion && !isChecked ? 0 : 1)
                    .animation(reduceMotion ? Motion.fade : Motion.setFill, value: isChecked)
                Text("\(setNumber)")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(GymColor.setUncheckedIcon)
                    .opacity(isChecked ? 0 : 1)
                    .animation(Motion.fade, value: isChecked)
                // The checkmark draws once the sweep has mostly finished.
                CheckmarkShape()
                    .trim(from: 0, to: isChecked ? 1 : 0)
                    .stroke(GymColor.onAccent, style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
                    .frame(width: 20, height: 20)
                    .animation(reduceMotion ? nil : (isChecked ? Motion.checkDraw.delay(0.26) : Motion.fade), value: isChecked)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle(scale: 0.94))
        .sensoryFeedback(trigger: isChecked) { _, checked in
            checked ? .impact(weight: .medium) : .impact(weight: .light)
        }
        .accessibilityLabel("Set \(setNumber)")
        .accessibilityValue(isChecked ? "Done" : "Not done")
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

private struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.20, y: rect.minY + rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.42, y: rect.minY + rect.height * 0.74))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.82, y: rect.minY + rect.height * 0.28))
        return path
    }
}

private struct RestTimerRow: View {
    let rest: RestDisplay
    let onTap: () -> Void

    var body: some View {
        let isScheduled = rest.isRunning

        Button(action: onTap) {
            TimelineView(.animation(minimumInterval: 0.25, paused: !isScheduled || rest.pausedAt != nil)) { context in
                let remaining = WorkoutLogic.remainingRestSeconds(
                    restEndsAt: rest.endsAt,
                    pausedAt: rest.pausedAt,
                    now: context.date
                )
                let isRunning = remaining > 0
                let fraction = isRunning ? Double(remaining) / Double(max(rest.totalSeconds, 1)) : 0

                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: isRunning ? "timer" : "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isRunning ? GymColor.accentText : GymColor.textSecondary)
                        Text(isRunning ? "Resting" : "Start rest")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isRunning ? GymColor.accentText : GymColor.textSecondary)
                        Spacer()
                        Text(WorkoutLogic.formatMinutesSeconds(isRunning ? remaining : rest.idleSeconds))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(isRunning ? GymColor.accentText : GymColor.textPrimary)
                            .contentTransition(.numericText(countsDown: true))
                            .animation(Motion.fade, value: remaining)
                    }
                    // Keeps the row at 46pt in both states so the queue below doesn't jump.
                    .frame(height: isRunning ? 32 : 46)
                    // A countdown bar that drains as rest runs out.
                    if isRunning {
                        GymProgressBar(value: fraction, track: GymColor.accent.opacity(0.18), height: 5)
                            .padding(.bottom, 9)
                    }
                }
                .padding(.horizontal, 14)
                .background(
                    isRunning ? GymColor.accentSoft : GymColor.tile,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rest timer")
                .accessibilityValue(
                    isRunning
                        ? "\(remaining) seconds remaining"
                        : "\(WorkoutLogic.formatMinutesSeconds(rest.idleSeconds)), not running"
                )
                .accessibilityHint(isRunning ? "Stops the rest timer" : "Starts the rest timer")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct WeightStepper: View {
    let weight: Double
    let unit: WeightUnit
    let onChange: (Double) -> Void

    @State private var isEnteringWeight = false
    @State private var weightText = ""

    var body: some View {
        HStack(spacing: 10) {
            StepButton(systemImage: "minus", label: "Decrease weight by 1", isEnabled: weight > 0) {
                onChange(max(0, weight - 1))
            }
            Button {
                weightText = weight == 0 ? "" : WorkoutLogic.formatWeight(weight)
                isEnteringWeight = true
            } label: {
                WeightText(value: weight, unit: unit, font: .title3.weight(.semibold))
                    .frame(minWidth: 76, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle(scale: 0.96))
            .accessibilityHint("Enter an exact weight")
            StepButton(systemImage: "plus", label: "Increase weight by 1", isEnabled: true) {
                onChange(weight + 1)
            }
        }
        .sensoryFeedback(.selection, trigger: weight)
        .alert("Working Load", isPresented: $isEnteringWeight) {
            TextField("Weight in \(unit.label)", text: $weightText)
                .keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if weightText.trimmed.isEmpty {
                    onChange(0)
                } else if let parsed = WorkoutLogic.parseWeight(weightText) {
                    onChange(parsed)
                }
            }
            .disabled(!weightText.trimmed.isEmpty && WorkoutLogic.parseWeight(weightText) == nil)
        } message: {
            Text("Enter the weight in \(unit.label), for example 22.5.")
        }
    }
}

private struct StepButton: View {
    let systemImage: String
    let label: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(GymColor.textPrimary)
                .frame(width: 44, height: 44)
                .background(GymColor.tile, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle(scale: 0.94))
        .buttonRepeatBehavior(.enabled)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}
