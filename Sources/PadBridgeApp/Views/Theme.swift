import SwiftUI

/// Tactile Hardware Telemetry visual language:
/// Deep anodized obsidian chassis, hairline specular top edges, strict semantic signal colors.
enum PadTheme {
    static let chassis   = Color(red: 0.035, green: 0.043, blue: 0.063)    // #090B10
    static let surface   = Color(red: 0.067, green: 0.082, blue: 0.118)    // #11151E
    static let surfaceHi = Color(red: 0.094, green: 0.114, blue: 0.161)    // #181D29
    static let recess    = Color(red: 0.024, green: 0.031, blue: 0.047)    // #06080C

    static let hairline  = Color.white.opacity(0.085)
    static let specular  = Color.white.opacity(0.18)

    static let cyan      = Color(red: 0.0,   green: 0.898, blue: 1.0)      // #00E5FF USB Wired
    static let emerald   = Color(red: 0.0,   green: 0.902, blue: 0.463)    // #00E676 DSU Locked / OK
    static let amber     = Color(red: 1.0,   green: 0.690, blue: 0.125)    // #FFB020 BLE / Warn
    static let coral     = Color(red: 1.0,   green: 0.231, blue: 0.361)    // #FF3B5C Spike / Pressed
    static let violet    = Color(red: 0.616, green: 0.420, blue: 1.0)      // #9D6BFF Mapping / HID

    static let ink       = Color.white.opacity(0.95)
    static let inkSub    = Color.white.opacity(0.58)
    static let inkMuted  = Color.white.opacity(0.35)
}

struct TelemetryGridBackground: View {
    var body: some View {
        ZStack {
            PadTheme.chassis
            Canvas { ctx, size in
                let step: CGFloat = 24
                let dot = Color.white.opacity(0.035)
                var x: CGFloat = 12
                while x < size.width {
                    var y: CGFloat = 12
                    while y < size.height {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)), with: .color(dot))
                        y += step
                    }
                    x += step
                }
            }
            // Subtle top radial ambient glow
            RadialGradient(
                colors: [PadTheme.cyan.opacity(0.06), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 520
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
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(PadTheme.surface)
                    // Hairline top specular sheen
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    (accent ?? Color.white).opacity(accent != nil ? 0.42 : 0.16),
                                    PadTheme.hairline,
                                    Color.white.opacity(0.04)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                }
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
            ? (accent ?? PadTheme.cyan).opacity(configuration.isPressed ? 0.72 : 0.92)
            : Color.white.opacity(configuration.isPressed ? 0.12 : 0.06)
        let border: Color = prominent
            ? (accent ?? PadTheme.cyan)
            : (accent?.opacity(0.42) ?? PadTheme.specular)

        configuration.label
            .font(.system(size: 10.5, weight: prominent ? .bold : .medium))
            .foregroundStyle(fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(bg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
    }
}

