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

enum TaillyTheme {
    static let background = Color(hex: 0x070A14)
    static let surface = Color(hex: 0x0F1527)
    static let card = Color(hex: 0x131A2F)
    static let cardSoft = Color(hex: 0x18213A)
    static let input = Color(hex: 0x0C1020)
    static let accent = Color(hex: 0xB95CFF)
    static let accentSoft = Color(hex: 0x8B5CF6)
    static let cyan = Color(hex: 0x32E6FF)
    static let muted = Color(hex: 0x8B93A7)
    static let border = Color(hex: 0x2A3150)
    static let success = Color(hex: 0x34D399)
    static let danger = Color(hex: 0xFF6B6B)
    static let navBackground = Color(hex: 0x0A0E1A).opacity(0.8)
    static let profileBannerStart = Color(hex: 0x141B31)
    static let profileBannerEnd = Color(hex: 0x0A0E18)
    static let backgroundTop = Color(hex: 0x11152A)
    static let backgroundBottom = Color(hex: 0x06080F)
    static let cornerRadius: CGFloat = 24

    static let accentGradient = LinearGradient(
        colors: [accent, accentSoft],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let panelGradient = LinearGradient(
        colors: [cardSoft, card],
        startPoint: .top,
        endPoint: .bottom
    )

    static let profileBannerGradient = LinearGradient(
        colors: [profileBannerStart, profileBannerEnd],
        startPoint: .top,
        endPoint: .bottom
    )
}

struct NebulaBackground: View {
    var body: some View {
        TaillyTheme.background.ignoresSafeArea()
    }
}

struct TaillyScreen<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(TaillyTheme.background.ignoresSafeArea())
            .foregroundStyle(.white)
            .tint(TaillyTheme.accent)
    }
}
