import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum GymColor {
    static let screenBg = Color(hex: 0xF3F3F6)
    static let surface = Color(hex: 0xFFFFFF)
    static let tile = Color(hex: 0xF0F0F3)
    static let numberCircle = Color(hex: 0xEEEEF1)
    static let cardShadow = Color.black.opacity(0.05)
    static let accentSoft = Color(hex: 0xE5531D, opacity: 0.12)
    static let textPrimary = Color(hex: 0x0B0B0B)
    static let textSecondary = Color(hex: 0x6E6E6E)
    static let ink = Color(hex: 0x0B0B0B)
    static let onInk = Color(hex: 0xFFFFFF)
    static let accent = Color(hex: 0xE5531D)
    /// Slightly deeper orange for filled buttons so white labels stay above 4.5:1 contrast.
    static let accentStrong = Color(hex: 0xD4430C)
    static let progressTrack = Color(hex: 0xE9E9ED)
    static let onAccent = Color(hex: 0xFFFFFF)
    static let accentText = Color(hex: 0xC22D06)
    static let setUnchecked = Color(hex: 0xF0F0F3)
    static let setUncheckedIcon = Color(hex: 0x8A8A8E)

    static let headerGradient = Gradient(stops: [
        .init(color: Color(hex: 0xA10901), location: 0),
        .init(color: Color(hex: 0xC22D06), location: 0.55),
        .init(color: Color(hex: 0xCB4313), location: 1),
    ])
    static let headerGlow = Color(hex: 0xFFAA6E, opacity: 0.38)
    static let onHeader = Color.white
    static let onHeaderSubtle = Color.white.opacity(0.8)
    static let headerTrack = Color.white.opacity(0.25)
}

enum Spacing {
    static let screenEdge: CGFloat = 16
    static let cardRadius: CGFloat = 18
    static let rowGap: CGFloat = 8
}

enum Motion {
    static let snappy = Animation.spring(response: 0.24, dampingFraction: 0.9)
    static let bouncy = Animation.spring(response: 0.28, dampingFraction: 0.62)
    static let fade = Animation.easeOut(duration: 0.18)
    static let checkDraw = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.22)
    /// Left-to-right "loading" sweep used when a set box fills in.
    static let setFill = Animation.timingCurve(0.65, 0, 0.35, 1, duration: 0.34)

    static func spring(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}
