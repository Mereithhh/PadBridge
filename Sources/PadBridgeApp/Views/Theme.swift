import SwiftUI

/// Matte Industrial Hardware Studio palette:
/// Calm anodized graphite surfaces, studio lighting, Xbox Emerald primary accent.
enum PadTheme {
    static let chassis   = Color(red: 0.055, green: 0.059, blue: 0.071)    // #0E0F12
    static let surface   = Color(red: 0.094, green: 0.100, blue: 0.118)    // #18191E
    static let surfaceHi = Color(red: 0.125, green: 0.133, blue: 0.157)    // #202228
    static let recess    = Color(red: 0.043, green: 0.047, blue: 0.055)    // #0B0C0E

    static let hairline  = Color.white.opacity(0.075)
    static let specular  = Color.white.opacity(0.14)

    // Primary Xbox Emerald & calm semantic accents
    static let cyan      = Color(red: 0.180, green: 0.898, blue: 0.482)    // #2EE57B (Primary Wired / Xbox Emerald)
    static let emerald   = Color(red: 0.133, green: 0.773, blue: 0.369)    // #22C55E (DSU Connected)
    static let amber     = Color(red: 0.961, green: 0.651, blue: 0.137)    // #F5A623 (BLE / Warn)
    static let coral     = Color(red: 0.949, green: 0.329, blue: 0.420)    // #F2546B (Spike / B)
    static let violet    = Color(red: 0.545, green: 0.490, blue: 0.980)    // #8B7DFA (Mapping / HID)
    static let sky       = Color(red: 0.220, green: 0.690, blue: 0.980)    // #38B0FA (Xbox X)

    static let ink       = Color.white.opacity(0.94)
    static let inkSub    = Color.white.opacity(0.56)
    static let inkMuted  = Color.white.opacity(0.34)
}

struct TelemetryGridBackground: View {
    var body: some View {
        ZStack {
            PadTheme.chassis
            // Subtle warm-neutral studio top spotlight (no noisy dot grid)
            RadialGradient(
                colors: [Color.white.opacity(0.045), PadTheme.emerald.opacity(0.025), .clear],
                center: UnitPoint(x: 0.5, y: 0.18),
                startRadius: 30,
                endRadius: 560
            )
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

struct TactileCard: ViewModifier {
    var accent: Color? = nil
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PadTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        (accent ?? Color.white).opacity(accent != nil ? 0.30 : 0.11),
                                        PadTheme.hairline,
                                        Color.white.opacity(0.03)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            )
    }
}

extension View {
    func tactileCard(accent: Color? = nil, padding: CGFloat = 14) -> some View {
        modifier(TactileCard(accent: accent, padding: padding))
    }
}

struct SectionHeaderLabel: View {
    let icon: String
    let title: String
    var accent: Color = PadTheme.cyan

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accent)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PadTheme.ink)
        }
    }
}

struct TactilePillButtonStyle: ButtonStyle {
    var accent: Color? = nil
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let fg: Color = prominent ? .black : (accent ?? PadTheme.ink)
        let bg: Color = prominent
            ? (accent ?? PadTheme.cyan).opacity(configuration.isPressed ? 0.72 : 0.94)
            : Color.white.opacity(configuration.isPressed ? 0.12 : 0.06)
        let border: Color = prominent
            ? (accent ?? PadTheme.cyan)
            : (accent?.opacity(0.32) ?? PadTheme.specular)

        configuration.label
            .font(.system(size: 11, weight: prominent ? .semibold : .medium))
            .foregroundStyle(fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(bg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
    }
}
