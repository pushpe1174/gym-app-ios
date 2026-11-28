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
            .tint(GymColor.accentStrong)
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

    /// White icons for toolbar buttons that sit on the orange header.
    func headerToolbarItem() -> some View {
        tint(GymColor.onHeader)
    }
}

/// A rounded bar that fills from the leading edge, used for workout and rest progress.
struct GymProgressBar: View {
    let value: Double
    var tint: Color = GymColor.accent
    var track: Color = GymColor.progressTrack
    var height: CGFloat = 6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(max(value, 0), 1)
        Capsule()
            .fill(track)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(tint)
                        .frame(width: clamped > 0 ? max(proxy.size.height, proxy.size.width * clamped) : 0)
                }
            }
            .frame(height: height)
            .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: clamped)
            .accessibilityHidden(true)
    }
}

/// One segment per set, filled for finished sets — matches the Live Activity.
struct SetSegments: View {
    let completed: Int
    let total: Int
    var height: CGFloat = 4

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Capsule()
                    .fill(index < completed ? GymColor.accent : GymColor.progressTrack)
                    .frame(height: height)
            }
        }
        .animation(Motion.fade, value: completed)
        .accessibilityHidden(true)
    }
}

/// A Strava-style stat: small caption above a bold number.
struct StatItem: View {
    let title: String
    let value: String
    var onHeader = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(onHeader ? GymColor.onHeaderSubtle : GymColor.textSecondary)
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(onHeader ? GymColor.onHeader : GymColor.textPrimary)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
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
