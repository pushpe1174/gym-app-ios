import SwiftUI

struct BetweenExerciseRestCard: View {
    let completedName: String
    let nextName: String
    let restEndsAt: Date
    let pausedAt: Date?
    var totalSeconds = 0
    let onSkip: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var countdownSize: CGFloat = 52

    var body: some View {
        VStack(spacing: 0) {
            Label("\(completedName) complete", systemImage: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(GymColor.textSecondary)
                .lineLimit(1)

            Text("REST TIME")
                .font(.caption.weight(.semibold))
                .tracking(1)
                .foregroundStyle(GymColor.textSecondary)
                .padding(.top, 14)

            TimelineView(.animation(minimumInterval: 0.25, paused: pausedAt != nil)) { context in
                let remaining = WorkoutLogic.remainingRestSeconds(
                    restEndsAt: restEndsAt,
                    pausedAt: pausedAt,
                    now: context.date
                )
                VStack(spacing: 6) {
                    Text(WorkoutLogic.formatMinutesSeconds(remaining))
                        .font(.system(size: countdownSize, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(GymColor.accentText)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(Motion.fade, value: remaining)
                        .accessibilityLabel("\(remaining) seconds of rest remaining")
                    if totalSeconds > 0 {
                        GymProgressBar(value: Double(remaining) / Double(totalSeconds), height: 6)
                            .padding(.horizontal, 24)
                    }
                }
                .padding(.bottom, 14)
            }

            Text("Next: \(nextName)")
                .font(.body.weight(.medium))
                .foregroundStyle(GymColor.textPrimary)
                .lineLimit(1)

            Button(action: onSkip) {
                Label("Skip Rest & Start Next", systemImage: "forward.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 30)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .controlSize(.large)
            .tint(GymColor.accentStrong)
            .padding(.top, 16)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .surfaceCard(cornerRadius: 22)
    }
}
