import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Dark surface with the app's orange as the single accent, matching the Dynamic Island.
private enum WidgetColor {
    static let accent = Color(red: 0xE5 / 255, green: 0x53 / 255, blue: 0x1D / 255)
    static let background = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x14 / 255)
    static let primary = Color.white
    static let subtle = Color.white.opacity(0.6)
    static let track = Color.white.opacity(0.14)
}

struct WorkoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, display: WorkoutDisplay(context: context))
                // Paint the background too, so light mode never falls back to a pale card.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(WidgetColor.background)
                .activityBackgroundTint(WidgetColor.background)
                .activitySystemActionForegroundColor(WidgetColor.subtle)
        } dynamicIsland: { context in
            let display = WorkoutDisplay(context: context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseBadge(symbol: display.symbol, size: 34)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StatusValue(display: display, font: .title2)
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // The leading region is too narrow for exercise names, so the title lives here.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(Text(display.title).font(.headline).foregroundStyle(WidgetColor.primary))  \(Text(display.subtitle).font(.subheadline).foregroundStyle(WidgetColor.subtle))")
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        ActionButton(display: display)
                    }
                }
            } compactLeading: {
                Image(systemName: display.symbol)
                    .foregroundStyle(WidgetColor.accent)
            } compactTrailing: {
                if let range = display.restRange {
                    Text(timerInterval: range, countsDown: true)
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                        .foregroundStyle(WidgetColor.accent)
                } else if display.showsSetProgress {
                    Text(display.setProgress)
                        .monospacedDigit()
                        .foregroundStyle(WidgetColor.primary)
                }
            } minimal: {
                Image(systemName: display.symbol)
                    .foregroundStyle(WidgetColor.accent)
            }
            .keylineTint(WidgetColor.accent)
        }
    }
}

/// Converts the raw activity state into what the views show. A rest that has run out
/// (the activity went stale at `restEndsAt`) is shown as "ready for the next set".
private struct WorkoutDisplay {
    enum Mode {
        case working
        case resting(ClosedRange<Date>)
        case restOver
        case paused
        case complete
    }

    let state: WorkoutActivityAttributes.ContentState
    let mode: Mode

    init(context: ActivityViewContext<WorkoutActivityAttributes>) {
        state = context.state
        switch context.state.phase {
        case .working:
            mode = .working
        case .paused:
            mode = .paused
        case .complete:
            mode = .complete
        case .resting:
            if let end = context.state.restEndsAt, end > .now, !context.isStale {
                let start = min(end.addingTimeInterval(-TimeInterval(context.state.restTotalSeconds)), .now)
                mode = .resting(start...end)
            } else {
                mode = .restOver
            }
        }
    }

    var restRange: ClosedRange<Date>? {
        if case .resting(let range) = mode { range } else { nil }
    }

    var showsSetProgress: Bool {
        switch mode {
        case .working, .restOver: state.targetSets > 0
        default: false
        }
    }

    var setProgress: String { "\(state.setNumber)/\(state.targetSets)" }

    var symbol: String {
        switch mode {
        case .working, .restOver: "dumbbell.fill"
        case .resting: "timer"
        case .paused: "pause.fill"
        case .complete: "checkmark.seal.fill"
        }
    }

    var title: String {
        switch mode {
        case .working: state.exerciseName
        case .resting: "Rest"
        case .restOver: "Rest over"
        case .paused: "Paused"
        case .complete: "Workout complete"
        }
    }

    var subtitle: String {
        switch mode {
        case .working, .restOver:
            // Weight and reps; the set count is already shown on the trailing side.
            guard mode.isRestOver else { return state.detail }
            return state.detail.isEmpty ? state.exerciseName : "\(state.exerciseName) · \(state.detail)"
        case .resting:
            return state.nextUp ?? state.exerciseName
        case .paused:
            return "Resume in the app to continue"
        case .complete:
            return "All sets done"
        }
    }
}

private extension WorkoutDisplay.Mode {
    var isRestOver: Bool {
        if case .restOver = self { true } else { false }
    }
}

private struct ActionButton: View {
    let display: WorkoutDisplay

    var body: some View {
        switch display.mode {
        case .working, .restOver:
            Button(intent: CompleteSetIntent()) {
                Label("Set done", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(WidgetColor.accent)
        case .resting:
            Button(intent: SkipRestIntent()) {
                Label("Skip rest", systemImage: "forward.fill")
                    .font(.headline)
                    .foregroundStyle(WidgetColor.primary)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.white)
        case .complete:
            Button(intent: FinishWorkoutIntent()) {
                Label("Finish workout", systemImage: "flag.checkered")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(WidgetColor.accent)
        case .paused:
            EmptyView()
        }
    }
}

/// Orange circle holding the phase symbol.
private struct PhaseBadge: View {
    let symbol: String
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(WidgetColor.accent)
            .frame(width: size, height: size)
            .background(WidgetColor.accent.opacity(0.18), in: Circle())
    }
}

/// The rest countdown in orange, or the set count with the target dimmed.
private struct StatusValue: View {
    let display: WorkoutDisplay
    let font: Font

    var body: some View {
        if let range = display.restRange {
            Text(timerInterval: range, countsDown: true)
                .font(font.monospacedDigit().weight(.semibold))
                .foregroundStyle(WidgetColor.accent)
                .multilineTextAlignment(.trailing)
        } else if display.showsSetProgress {
            Text("\(Text("\(display.state.setNumber)").foregroundStyle(WidgetColor.primary))\(Text("/\(display.state.targetSets)").foregroundStyle(WidgetColor.subtle))")
                .font(font.monospacedDigit().weight(.semibold))
        }
    }
}

/// A countdown bar while resting; otherwise one segment per set, filled for finished sets.
private struct ProgressIndicator: View {
    let display: WorkoutDisplay

    /// Beyond this many sets the segments get too thin to read, so they're hidden.
    private static let maxSegments = 10

    var body: some View {
        if let range = display.restRange {
            ProgressView(timerInterval: range, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(WidgetColor.accent)
        } else if display.showsSetProgress, display.state.targetSets <= Self.maxSegments {
            let finished = display.state.setNumber - 1
            HStack(spacing: 4) {
                ForEach(0..<display.state.targetSets, id: \.self) { index in
                    Capsule()
                        .fill(index < finished ? WidgetColor.accent : WidgetColor.track)
                        .frame(height: 4)
                }
            }
        }
    }
}

private struct LockScreenView: View {
    let attributes: WorkoutActivityAttributes
    let display: WorkoutDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                PhaseBadge(symbol: display.symbol, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(attributes.dayName.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(WidgetColor.subtle)
                    Text(display.title)
                        .font(.headline)
                        .foregroundStyle(WidgetColor.primary)
                        .lineLimit(1)
                    Text(display.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(WidgetColor.subtle)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                // Fixed width fits "10:00"; long names wrap instead of squeezing the countdown.
                StatusValue(display: display, font: .title)
                    .frame(width: 90, alignment: .trailing)
            }
            ProgressIndicator(display: display)
            ActionButton(display: display)
        }
        .padding(16)
    }
}

#Preview("Lock Screen", as: .content, using: WorkoutActivityAttributes(dayID: UUID(), dayName: "Push Day")) {
    WorkoutLiveActivityWidget()
} contentStates: {
    WorkoutActivityAttributes.ContentState(
        phase: .working, exerciseName: "Bench Press", setNumber: 2, targetSets: 4,
        detail: "60 kg · 8–12 reps", restEndsAt: nil, restTotalSeconds: 120, nextUp: nil
    )
    WorkoutActivityAttributes.ContentState(
        phase: .resting, exerciseName: "Bench Press", setNumber: 3, targetSets: 4,
        detail: "60 kg · 8–12 reps", restEndsAt: .now.addingTimeInterval(84), restTotalSeconds: 120,
        nextUp: "Next: Tricep Pushdown"
    )
    WorkoutActivityAttributes.ContentState(
        phase: .complete, exerciseName: "Tricep Pushdown", setNumber: 3, targetSets: 3,
        detail: "32.5 kg · 10–12 reps", restEndsAt: nil, restTotalSeconds: 90, nextUp: nil
    )
}
