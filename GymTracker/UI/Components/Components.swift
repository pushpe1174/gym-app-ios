import SwiftUI

struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.98
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

extension View {
    func primaryActionStyle() -> some View {
        self
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(GymColor.ink)
    }

    func secondaryActionStyle() -> some View {
        self
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(GymColor.accentText)
    }

    func surfaceCard(cornerRadius: CGFloat = Spacing.cardRadius) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(GymColor.surface)
                .shadow(color: GymColor.cardShadow, radius: 6, y: 2)
        )
    }

    /// Pins a main action to the bottom with a fade so scrolling content doesn't collide with it.
    func bottomActionBar() -> some View {
        self
            .padding(.horizontal, Spacing.screenEdge)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background {
                LinearGradient(
                    stops: [
                        .init(color: GymColor.screenBg.opacity(0), location: 0),
                        .init(color: GymColor.screenBg, location: 0.35),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea(edges: .bottom)
            }
    }

    func headerNavigationStyle() -> some View {
        self
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

struct FullWidthLabel: View {
    let title: String
    var systemImage: String?

    var body: some View {
        Group {
            if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .font(.headline)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

struct GradientHeader<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .background(alignment: .top) {
                HeaderBackground()
                    .ignoresSafeArea(edges: .top)
            }
    }
}

private struct HeaderBackground: View {
    private let shape = UnevenRoundedRectangle(
        bottomLeadingRadius: 24,
        bottomTrailingRadius: 24,
        style: .continuous
    )

    var body: some View {
        shape
            .fill(LinearGradient(gradient: GymColor.headerGradient, startPoint: .top, endPoint: .bottom))
            .overlay {
                GeometryReader { proxy in
                    EllipticalGradient(colors: [GymColor.headerGlow, GymColor.headerGlow.opacity(0)])
                        .frame(width: proxy.size.width * 2.4, height: proxy.size.height * 1.8)
                        .position(x: proxy.size.width, y: proxy.size.height)
                }
                .clipShape(shape)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct HeaderTitle: View {
    let caption: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(caption)
                .font(.caption.weight(.semibold))
                .tracking(1)
                .foregroundStyle(GymColor.onHeaderSubtle)
                .lineLimit(1)
            Text(title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(GymColor.onHeader)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A light dashed row used for "add" actions inside lists, so it doesn't compete with the main button.
struct AddRowButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymColor.accentText)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: Spacing.cardRadius, style: .continuous)
                        .strokeBorder(GymColor.accentText.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(GymColor.textSecondary)
            .contentTransition(.numericText())
            .accessibilityAddTraits(.isHeader)
    }
}

struct WeightText: View {
    let value: Double
    let unit: WeightUnit
    var font: Font = .body.weight(.semibold)

    var body: some View {
        let formatted = WorkoutLogic.formatWeight(value)
        let parts = WorkoutLogic.splitDecimal(formatted)
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            Text(parts.integer)
                .foregroundStyle(GymColor.textPrimary)
            Text(parts.fraction)
                .foregroundStyle(GymColor.textSecondary)
            Text(" \(unit.label)")
                .font(.footnote.weight(.medium))
                .foregroundStyle(GymColor.textSecondary)
        }
        .font(font)
        .monospacedDigit()
        .lineLimit(1)
        .contentTransition(.numericText(value: value))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(formatted) \(unit.label)")
    }
}
