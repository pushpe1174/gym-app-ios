import SwiftUI

/// A snapshot of the session taken the moment the lifter finishes, before ticked sets are cleared.
struct WorkoutSummary: Identifiable, Equatable {
    let id = UUID()
    let dayName: String
    let elapsedSeconds: TimeInterval
    let completedSets: Int
    let totalSets: Int
    let exerciseCount: Int

    init(day: WorkoutDay, state: SessionState, now: Date = .now) {
        let exercises = day.orderedExercises
        let end = state.pausedAt ?? now
        dayName = day.name
        elapsedSeconds = max(0, end.timeIntervalSince(state.startedAt) - state.pausedAccumulated)
        completedSets = exercises.reduce(0) { $0 + $1.completedSets }
        totalSets = exercises.reduce(0) { $0 + $1.targetSets }
        exerciseCount = exercises.filter { $0.completedSets > 0 }.count
    }

    var elapsedText: String {
        let pattern: Duration.TimeFormatStyle.Pattern = elapsedSeconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(elapsedSeconds).formatted(.time(pattern: pattern))
    }
}

// MARK: - Start

/// A short "Let's go" splash shown over the workout right after it starts. Tap to skip.
struct WorkoutStartOverlay: View {
    let dayName: String
    let exerciseCount: Int
    let totalSets: Int
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var pulse = 0

    var body: some View {
        ZStack {
            LinearGradient(gradient: GymColor.headerGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            RadialGradient(colors: [GymColor.headerGlow, .clear], center: .center, startRadius: 10, endRadius: 320)
                .scaleEffect(isShown && !reduceMotion ? 1.2 : 0.6)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 76, weight: .bold))
                    .foregroundStyle(GymColor.onHeader)
                    .symbolEffect(.bounce, value: pulse)
                    .scaleEffect(isShown || reduceMotion ? 1 : 0.3)
                    .rotationEffect(.degrees(isShown || reduceMotion ? 0 : -25))
                Text("LET'S GO")
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(GymColor.onHeader)
                    .offset(y: isShown || reduceMotion ? 0 : 30)
                VStack(spacing: 4) {
                    Text(dayName)
                        .font(.title3.weight(.semibold))
                    Text("\(exerciseCount) exercises · \(totalSets) sets")
                        .font(.subheadline)
                        .monospacedDigit()
                }
                .foregroundStyle(GymColor.onHeaderSubtle)
                .multilineTextAlignment(.center)
                .offset(y: isShown || reduceMotion ? 0 : 20)
            }
            .padding(32)
            .opacity(isShown ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onDismiss)
        .sensoryFeedback(.impact(weight: .heavy), trigger: pulse)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Starts your workout")
        .task {
            withAnimation(reduceMotion ? Motion.fade : Motion.bouncy) { isShown = true }
            try? await Task.sleep(for: .milliseconds(250))
            pulse += 1
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled else { return }
            onDismiss()
        }
    }
}

// MARK: - Finish

/// Full-screen celebration with confetti and the session's stats.
struct WorkoutFinishedView: View {
    let summary: WorkoutSummary
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var trophyBounce = 0

    var body: some View {
        ZStack {
            LinearGradient(gradient: GymColor.headerGradient, startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            if !reduceMotion {
                ConfettiView()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 0) {
                Spacer()

                Image(systemName: "trophy.fill")
                    .font(.system(size: 88, weight: .bold))
                    .foregroundStyle(.yellow.gradient)
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                    .symbolEffect(.bounce, value: trophyBounce)
                    .scaleEffect(isShown || reduceMotion ? 1 : 0.2)
                    .rotationEffect(.degrees(isShown || reduceMotion ? 0 : -30))
                    .accessibilityHidden(true)

                Text("Workout Complete!")
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(GymColor.onHeader)
                    .multilineTextAlignment(.center)
                    .padding(.top, 20)
                    .offset(y: isShown || reduceMotion ? 0 : 24)
                Text(summary.dayName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(GymColor.onHeaderSubtle)
                    .padding(.top, 4)
                    .offset(y: isShown || reduceMotion ? 0 : 24)

                HStack(spacing: 0) {
                    StatItem(title: "TIME", value: summary.elapsedText, onHeader: true)
                        .frame(maxWidth: .infinity)
                    StatItem(title: "SETS", value: "\(summary.completedSets)/\(summary.totalSets)", onHeader: true)
                        .frame(maxWidth: .infinity)
                    StatItem(title: "EXERCISES", value: "\(summary.exerciseCount)", onHeader: true)
                        .frame(maxWidth: .infinity)
                }
                .padding(.vertical, 16)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 32)
                .scaleEffect(isShown || reduceMotion ? 1 : 0.9)

                Spacer()

                Button(action: onDone) {
                    Text("Done")
                        .font(.headline)
                        .foregroundStyle(GymColor.accentText)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(GymColor.onHeader, in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
            .opacity(isShown ? 1 : 0)
        }
        .sensoryFeedback(.success, trigger: trophyBounce)
        .task {
            withAnimation(reduceMotion ? Motion.fade : Motion.bouncy.delay(0.1)) { isShown = true }
            try? await Task.sleep(for: .milliseconds(350))
            trophyBounce += 1
        }
    }
}

/// Confetti that bursts up from the bottom, then falls with gravity and fades out.
private struct ConfettiView: View {
    private struct Piece {
        let x: Double
        let velocityX: Double
        let velocityY: Double
        let delay: Double
        let spin: Double
        let size: CGSize
        let color: Color
        let isCircle: Bool
    }

    private static let colors: [Color] = [.yellow, .white, .orange, Color(hex: 0xFFD3B5), .pink, .mint]
    private static let duration: Double = 3.6
    private static let gravity: Double = 900

    @State private var pieces: [Piece] = (0..<90).map { _ in
        Piece(
            x: .random(in: 0.1...0.9),
            velocityX: .random(in: -160...160),
            velocityY: .random(in: -1100 ... -650),
            delay: .random(in: 0...0.35),
            spin: .random(in: -8...8),
            size: CGSize(width: .random(in: 6...11), height: .random(in: 9...16)),
            color: colors.randomElement() ?? .white,
            isCircle: Bool.random()
        )
    }
    @State private var startDate = Date.now
    @State private var isFinished = false

    var body: some View {
        // Stops redrawing once the last piece has faded out.
        TimelineView(.animation(minimumInterval: nil, paused: isFinished)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)
            Canvas { context, size in
                guard elapsed < Self.duration else { return }
                for piece in pieces {
                    let t = elapsed - piece.delay
                    guard t > 0 else { continue }
                    let x = piece.x * size.width + piece.velocityX * t
                    let y = size.height + piece.velocityY * t + 0.5 * Self.gravity * t * t
                    let fade = min(1, max(0, (Self.duration - elapsed) / 0.8))
                    var pieceContext = context
                    pieceContext.opacity = fade
                    pieceContext.translateBy(x: x, y: y)
                    pieceContext.rotate(by: .radians(piece.spin * t))
                    let rect = CGRect(origin: CGPoint(x: -piece.size.width / 2, y: -piece.size.height / 2), size: piece.size)
                    let shape = piece.isCircle ? Path(ellipseIn: rect.insetBy(dx: 0, dy: 2)) : Path(rect)
                    pieceContext.fill(shape, with: .color(piece.color))
                }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            isFinished = true
        }
    }
}

#Preview("Start") {
    WorkoutStartOverlay(dayName: "Push Day", exerciseCount: 5, totalSets: 17) {}
}
