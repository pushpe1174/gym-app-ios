import SwiftUI

/// Branded loading screen shown briefly on launch while the app restores its state.
struct LaunchView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        ZStack {
            LinearGradient(gradient: GymColor.headerGradient, startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(GymColor.onHeader)
                    .rotationEffect(.degrees(appeared ? 0 : -30))
                    .scaleEffect(appeared ? 1 : 0.6)

                Text("Shredz")
                    .font(.largeTitle.weight(.heavy))
                    .foregroundStyle(GymColor.onHeader)

                ProgressView()
                    .tint(GymColor.onHeaderSubtle)
                    .padding(.top, 8)
            }
            .opacity(appeared ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loading Shredz")
        .onAppear {
            withAnimation(Motion.spring(Motion.bouncy, reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }
}

#Preview {
    LaunchView()
}
