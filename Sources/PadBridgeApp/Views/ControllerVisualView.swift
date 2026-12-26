import SwiftUI

/// High-craft industrial vector rendering of the 8BitDo Ultimate Mobile Gaming Controller (Xbox Edition)
/// telescopic stretch gamepad, plus a clean standard gamepad mode for non-telescopic controllers.
struct ControllerVisualView: View {
    let snapshot: GamepadSnapshot
    let capabilities: HardwareCapabilities
    let showSwitchLabels: Bool
    let triggerThreshold: UInt8
    let accent: Color
    var onSelectPaddlesInfo: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            if capabilities.formFactor == .telescopicXbox {
                telescopicXboxDeck
            } else {
                standardGamepadDeck
            }
        }
        .tactileCard(padding: 16)
    }

    // MARK: - 8BitDo Ultimate Mobile (Xbox Edition) Telescopic Stretch Controller

    private var telescopicXboxDeck: some View {
        VStack(spacing: 12) {
            // Top bar: Left & Right sculpted shoulder triggers aligned with the two telescopic wings
            HStack(spacing: 0) {
                HStack(spacing: 8) {
                    ShoulderTriggerBar(
                        label: showSwitchLabels ? "ZL · LT" : "LT",
                        value: snapshot.lt,
                        threshold: triggerThreshold,
                        accent: accent,
                        alignRight: false
                    )
                    ShoulderBumperCap(
                        label: showSwitchLabels ? "L" : "LB",
                        pressed: snapshot.buttons.lb,
                        accent: accent
                    )
                }
                .frame(width: 226)

                Spacer()

                // Subtle center status pill above the telescopic bridge
                HStack(spacing: 6) {
                    Circle()
                        .fill(snapshot.connected ? accent : PadTheme.inkMuted)
                        .frame(width: 6, height: 6)
                        .shadow(color: snapshot.connected ? accent.opacity(0.8) : .clear, radius: 4)
                    Text(snapshot.buttons.activeNames.isEmpty ? "8BitDo Ultimate Mobile · Xbox" : snapshot.buttons.activeNames.joined(separator: " + "))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(snapshot.buttons.activeNames.isEmpty ? PadTheme.inkSub : accent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(PadTheme.recess)
                .overlay(Capsule().stroke(PadTheme.hairline, lineWidth: 1))
                .clipShape(Capsule())

                Spacer()

                HStack(spacing: 8) {
                    ShoulderBumperCap(
                        label: showSwitchLabels ? "R" : "RB",
                        pressed: snapshot.buttons.rb,
                        accent: accent
                    )
                    ShoulderTriggerBar(
                        label: showSwitchLabels ? "ZR · RT" : "RT",
                        value: snapshot.rt,
                        threshold: triggerThreshold,
                        accent: accent,
                        alignRight: true
                    )
                }
                .frame(width: 226)
            }

            // Sculpted Telescopic Stretch Controller Body
            ZStack {
                // Rear P1 & P2 back paddles positioned cleanly outside the lower grip curves (zero overlap)
                HStack {
                    BackPaddleTab(label: "P1", subtitle: "左背键", isLeft: true, action: onSelectPaddlesInfo)
                        .offset(x: -4, y: 74)
                    Spacer()
                    BackPaddleTab(label: "P2", subtitle: "右背键", isLeft: false, action: onSelectPaddlesInfo)
                        .offset(x: 4, y: 74)
                }
                .frame(maxWidth: 660)

                // Center Telescopic Stretch Bridge (tucked seamlessly into both inner grip rails)
                TelescopicBridgeChassis(connected: snapshot.connected, accent: accent)
                    .frame(width: 262, height: 152)
                    .offset(y: -10)

                // Left & Right Ergonomic Sculpted Grip Wings
                HStack(spacing: 196) {
                    // LEFT WING
                    ZStack {
                        ErgonomicGripShape(isLeft: true)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.20, green: 0.21, blue: 0.24), Color(red: 0.11, green: 0.12, blue: 0.145)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                ErgonomicGripShape(isLeft: true)
                                    .stroke(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 1.2
                                    )
                            )
                            .shadow(color: .black.opacity(0.55), radius: 18, y: 10)

                        // Left wing controls cleanly seated inside the matte ergonomic grip
                        MicroButton(symbol: "rectangle.on.rectangle", pressed: snapshot.buttons.back, accent: accent)
                            .offset(x: 52, y: -56)

                        SculptedThumbstick(
                            label: "L",
                            x: snapshot.lx,
                            y: snapshot.ly,
                            pressed: snapshot.buttons.l3,
                            accent: accent
                        )
                        .offset(x: -10, y: -34)

                        SculptedDPad(buttons: snapshot.buttons, accent: accent)
                            .offset(x: 4, y: 34)

                        // Hardware Star & Profile buttons tucked comfortably inside inner palm curve
                        HStack(spacing: 7) {
                            HardwareUtilDot(symbol: "star.fill", label: "★")
                            HardwareUtilDot(symbol: "slider.horizontal.3", label: "P")
                        }
                        .offset(x: 48, y: 42)
                    }
                    .frame(width: 176, height: 222)

                    // RIGHT WING
                    ZStack {
                        ErgonomicGripShape(isLeft: false)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.20, green: 0.21, blue: 0.24), Color(red: 0.11, green: 0.12, blue: 0.145)],
                                    startPoint: .topTrailing,
                                    endPoint: .bottomLeading
                                )
                            )
                            .overlay(
                                ErgonomicGripShape(isLeft: false)
                                    .stroke(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 1.2
                                    )
                            )
                            .shadow(color: .black.opacity(0.55), radius: 18, y: 10)

                        // Right wing controls cleanly seated inside the matte ergonomic grip
                        MicroButton(symbol: "line.3.horizontal", pressed: snapshot.buttons.start, accent: accent)
                            .offset(x: -52, y: -56)

                        XboxFaceDiamond(
                            buttons: snapshot.buttons,
                            showSwitchLabels: showSwitchLabels
                        )
                        .offset(x: 10, y: -34)

                        SculptedThumbstick(
                            label: "R",
                            x: snapshot.rx,
                            y: snapshot.ry,
                            pressed: snapshot.buttons.r3,
                            accent: accent
                        )
                        .offset(x: -2, y: 34)

                        XboxNexusButton(
                            pressed: snapshot.buttons.guide,
                            connected: snapshot.connected,
                            accent: accent
                        )
                        .offset(x: -52, y: 42)
                    }
                    .frame(width: 176, height: 222)
                }
            }
            .frame(height: 236)
        }
    }

    // MARK: - Standard Non-Telescopic Gamepad Deck

    private var standardGamepadDeck: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ShoulderTriggerBar(label: showSwitchLabels ? "ZL · LT" : "LT", value: snapshot.lt, threshold: triggerThreshold, accent: accent, alignRight: false)
                ShoulderBumperCap(label: showSwitchLabels ? "L" : "LB", pressed: snapshot.buttons.lb, accent: accent)
                Spacer()
                ShoulderBumperCap(label: showSwitchLabels ? "R" : "RB", pressed: snapshot.buttons.rb, accent: accent)
                ShoulderTriggerBar(label: showSwitchLabels ? "ZR · RT" : "RT", value: snapshot.rt, threshold: triggerThreshold, accent: accent, alignRight: true)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.19, green: 0.20, blue: 0.23), Color(red: 0.10, green: 0.11, blue: 0.135)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 42, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1.2)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                    .frame(width: 470, height: 210)

                HStack(spacing: 38) {
                    VStack(spacing: 16) {
                        SculptedThumbstick(label: "L", x: snapshot.lx, y: snapshot.ly, pressed: snapshot.buttons.l3, accent: accent)
                        SculptedDPad(buttons: snapshot.buttons, accent: accent)
                    }

                    VStack(spacing: 18) {
                        XboxNexusButton(pressed: snapshot.buttons.guide, connected: snapshot.connected, accent: accent)
                        HStack(spacing: 18) {
                            MicroButton(symbol: "rectangle.on.rectangle", pressed: snapshot.buttons.back, accent: accent)
                            MicroButton(symbol: "line.3.horizontal", pressed: snapshot.buttons.start, accent: accent)
                        }
                    }

                    VStack(spacing: 16) {
                        XboxFaceDiamond(buttons: snapshot.buttons, showSwitchLabels: showSwitchLabels)
                        SculptedThumbstick(label: "R", x: snapshot.rx, y: snapshot.ry, pressed: snapshot.buttons.r3, accent: accent)
                    }
                }
            }
            .frame(height: 236)
        }
    }
}

// MARK: - Bespoke Telescopic Shapes & Hardware Components

private struct ErgonomicGripShape: Shape {
    let isLeft: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        // Sculpted left ergonomic grip silhouette (mirrored cleanly when !isLeft)
        p.move(to: CGPoint(x: w * 0.88, y: h * 0.04))
        // Top shoulder arch
        p.addCurve(
            to: CGPoint(x: w * 0.16, y: h * 0.20),
            control1: CGPoint(x: w * 0.50, y: h * 0.01),
            control2: CGPoint(x: w * 0.22, y: h * 0.06)
        )
        // Outer ergonomic palm curve
        p.addCurve(
            to: CGPoint(x: w * 0.08, y: h * 0.84),
            control1: CGPoint(x: w * 0.04, y: h * 0.42),
            control2: CGPoint(x: w * 0.01, y: h * 0.68)
        )
        // Rounded bottom handle horn
        p.addCurve(
            to: CGPoint(x: w * 0.52, y: h * 0.94),
            control1: CGPoint(x: w * 0.15, y: h * 0.99),
            control2: CGPoint(x: w * 0.40, y: h * 1.01)
        )
        // Inner thumb cutaway back up to telescopic rail
        p.addCurve(
            to: CGPoint(x: w * 0.92, y: h * 0.72),
            control1: CGPoint(x: w * 0.66, y: h * 0.86),
            control2: CGPoint(x: w * 0.78, y: h * 0.76)
        )
        // Inner vertical clamp edge meeting the telescopic bridge
        p.addLine(to: CGPoint(x: w * 0.96, y: h * 0.12))
        p.addQuadCurve(to: CGPoint(x: w * 0.88, y: h * 0.04), control: CGPoint(x: w * 0.96, y: h * 0.04))
        p.closeSubpath()

        if isLeft {
            return p
        } else {
            let mirror = CGAffineTransform(translationX: w, y: 0).scaledBy(x: -1, y: 1)
            return p.applying(mirror)
        }
    }
}

private struct TelescopicBridgeChassis: View {
    let connected: Bool
    let accent: Color

    var body: some View {
        ZStack {
            // Outer anodized stretch spine
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.11, green: 0.12, blue: 0.145), Color(red: 0.075, green: 0.08, blue: 0.098)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.09), lineWidth: 1)
                )

            // Recessed smartphone cradle with rubberized horizontal grooves
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.38))
                .overlay(
                    VStack(spacing: 7) {
                        ForEach(0..<11, id: \.self) { _ in
                            Rectangle()
                                .fill(Color.white.opacity(0.032))
                                .frame(height: 1)
                        }
                    }
                    .padding(.horizontal, 26)
                )
                .overlay(
                    // Left & Right silicone phone-cushion rails
                    HStack {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 6, height: 110)
                        Spacer()
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 6, height: 110)
                    }
                    .padding(.horizontal, 12)
                )
                .padding(8)

            // Subtle engraved studio badge in the telescopic cradle
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(PadTheme.inkMuted)
                    Text("TELESCOPIC BRIDGE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(PadTheme.inkMuted)
                }
                Text("8BitDo × XBOX")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(Color.white.opacity(0.28))
                if connected {
                    HStack(spacing: 4) {
                        Circle().fill(accent).frame(width: 5, height: 5)
                        Text("USB-C DIRECT")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(accent.opacity(0.85))
                    }
                    .padding(.top, 2)
                }
            }
        }
    }
}

private struct BackPaddleTab: View {
    let label: String
    let subtitle: String
    let isLeft: Bool
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 4) {
                if !isLeft {
                    Text(subtitle)
                        .font(.system(size: 9))
                        .foregroundStyle(PadTheme.inkMuted)
                }
                Text(label)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(PadTheme.inkSub)
                if isLeft {
                    Text(subtitle)
                        .font(.system(size: 9))
                        .foregroundStyle(PadTheme.inkMuted)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(PadTheme.surfaceHi)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    )
            )
        }
        .buttonStyle(.plain)
        .help("P1/P2 为手柄板载硬件背键：按住目标键 + 按 P1/P2 绑定")
    }
}

private struct SculptedThumbstick: View {
    let label: String
    let x: Double
    let y: Double
    let pressed: Bool
    let accent: Color

    var body: some View {
        ZStack {
            // Recessed stick well + subtle Hall-effect silver anti-friction ring
            Circle()
                .fill(Color.black.opacity(0.62))
                .frame(width: 58, height: 58)
                .overlay(
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 2
                        )
                )

            // Moving concave thumbstick cap
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.25, green: 0.27, blue: 0.30), Color(red: 0.12, green: 0.13, blue: 0.15)],
                            center: .topLeading,
                            startRadius: 2,
                            endRadius: 24
                        )
                    )
                    .overlay(
                        Circle()
                            .stroke(pressed ? accent : Color.white.opacity(0.22), lineWidth: pressed ? 2.2 : 1.2)
                    )
                    .shadow(color: pressed ? accent.opacity(0.75) : .black.opacity(0.6), radius: pressed ? 9 : 6, y: 3)

                // Concave inner rim
                Circle()
                    .stroke(Color.black.opacity(0.45), lineWidth: 2)
                    .frame(width: 24, height: 24)

                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(pressed ? accent : Color.white.opacity(0.45))
            }
            .frame(width: 36, height: 36)
            .offset(x: x * 14, y: -y * 14)
        }
    }
}

private struct SculptedDPad: View {
    let buttons: PadButtons
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.32))
                .frame(width: 62, height: 62)

            arm(pressed: buttons.dpadUp).frame(width: 17, height: 22).offset(y: -17)
            arm(pressed: buttons.dpadDown).frame(width: 17, height: 22).offset(y: 17)
            arm(pressed: buttons.dpadLeft).frame(width: 22, height: 17).offset(x: -17)
            arm(pressed: buttons.dpadRight).frame(width: 22, height: 17).offset(x: 17)

            Circle()
                .fill(Color(red: 0.14, green: 0.15, blue: 0.17))
                .frame(width: 15, height: 15)
        }
        .frame(width: 64, height: 64)
    }

    private func arm(pressed: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(pressed ? accent : Color(red: 0.16, green: 0.17, blue: 0.20))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(pressed ? accent : Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: pressed ? accent.opacity(0.75) : .black.opacity(0.4), radius: pressed ? 7 : 2, y: 1)
    }
}

private struct XboxFaceDiamond: View {
    let buttons: PadButtons
    let showSwitchLabels: Bool

    var body: some View {
        ZStack {
            // North: Xbox Y (Amber) / Switch X
            XboxDomeButton(xbox: "Y", switchHint: showSwitchLabels ? "X" : nil, color: PadTheme.amber, pressed: buttons.y)
                .offset(y: -25)
            // South: Xbox A (Green) / Switch B
            XboxDomeButton(xbox: "A", switchHint: showSwitchLabels ? "B" : nil, color: PadTheme.emerald, pressed: buttons.a)
                .offset(y: 25)
            // West: Xbox X (Sky Blue) / Switch Y
            XboxDomeButton(xbox: "X", switchHint: showSwitchLabels ? "Y" : nil, color: PadTheme.sky, pressed: buttons.x)
                .offset(x: -25)
            // East: Xbox B (Coral Red) / Switch A
            XboxDomeButton(xbox: "B", switchHint: showSwitchLabels ? "A" : nil, color: PadTheme.coral, pressed: buttons.b)
                .offset(x: 25)
        }
        .frame(width: 82, height: 82)
    }
}

private struct XboxDomeButton: View {
    let xbox: String
    let switchHint: String?
    let color: Color
    let pressed: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    pressed
                        ? LinearGradient(colors: [color, color.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [Color(red: 0.14, green: 0.15, blue: 0.18), Color(red: 0.08, green: 0.09, blue: 0.11)], startPoint: .top, endPoint: .bottom)
                )
                .overlay(
                    Circle()
                        .stroke(pressed ? color : Color.white.opacity(0.16), lineWidth: 1.2)
                )
                .shadow(color: pressed ? color.opacity(0.85) : .black.opacity(0.5), radius: pressed ? 10 : 3, y: 2)

            VStack(spacing: -2) {
                Text(xbox)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(pressed ? .black : color)
                if let hint = switchHint {
                    Text(hint)
                        .font(.system(size: 6.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(pressed ? .black.opacity(0.65) : PadTheme.inkMuted)
                }
            }
        }
        .frame(width: 26, height: 26)
        .scaleEffect(pressed ? 0.91 : 1.0)
    }
}

private struct XboxNexusButton: View {
    let pressed: Bool
    let connected: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            pressed ? accent : (connected ? Color.white.opacity(0.24) : Color.white.opacity(0.08)),
                            Color(red: 0.09, green: 0.10, blue: 0.12)
                        ],
                        center: .center,
                        startRadius: 1,
                        endRadius: 16
                    )
                )
                .overlay(
                    Circle().stroke(connected ? accent.opacity(pressed ? 1.0 : 0.65) : Color.white.opacity(0.15), lineWidth: 1.4)
                )
                .shadow(color: connected ? accent.opacity(pressed ? 0.9 : 0.45) : .clear, radius: pressed ? 12 : 7)

            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(pressed ? .black : (connected ? Color.white.opacity(0.92) : PadTheme.inkMuted))
        }
        .frame(width: 26, height: 26)
    }
}

private struct MicroButton: View {
    let symbol: String
    let pressed: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(pressed ? accent : Color(red: 0.13, green: 0.14, blue: 0.17))
                .overlay(Circle().stroke(pressed ? accent : Color.white.opacity(0.16), lineWidth: 1))
                .shadow(color: pressed ? accent.opacity(0.75) : .clear, radius: 6)
            Image(systemName: symbol)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(pressed ? .black : PadTheme.inkSub)
        }
        .frame(width: 20, height: 20)
    }
}

private struct HardwareUtilDot: View {
    let symbol: String
    let label: String

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.12, green: 0.13, blue: 0.16))
                .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 0.9))
            Image(systemName: symbol)
                .font(.system(size: 7.5, weight: .semibold))
                .foregroundStyle(PadTheme.inkMuted)
        }
        .frame(width: 18, height: 18)
    }
}

private struct ShoulderBumperCap: View {
    let label: String
    let pressed: Bool
    let accent: Color

    var body: some View {
        Text(label)
            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            .foregroundStyle(pressed ? .black : PadTheme.inkSub)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(pressed ? accent : PadTheme.surfaceHi)
                    .overlay(Capsule().stroke(pressed ? accent : PadTheme.specular, lineWidth: 1))
            )
            .shadow(color: pressed ? accent.opacity(0.75) : .clear, radius: 7)
    }
}

private struct ShoulderTriggerBar: View {
    let label: String
    let value: UInt8
    let threshold: UInt8
    let accent: Color
    let alignRight: Bool

    var body: some View {
        let pct = Double(value) / 255.0
        let active = value >= threshold
        VStack(alignment: alignRight ? .trailing : .leading, spacing: 4) {
            HStack {
                if alignRight {
                    Text(String(format: "%3d", value))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(active ? PadTheme.ink : PadTheme.inkMuted)
                    Spacer()
                    Text(label)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(active ? accent : PadTheme.inkSub)
                } else {
                    Text(label)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(active ? accent : PadTheme.inkSub)
                    Spacer()
                    Text(String(format: "%3d", value))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(active ? PadTheme.ink : PadTheme.inkMuted)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: alignRight ? .trailing : .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.07))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(active ? accent : accent.opacity(0.55))
                        .frame(width: max(0, geo.size.width * pct))
                        .shadow(color: active ? accent.opacity(0.5) : .clear, radius: 4)
                }
            }
            .frame(height: 8)
        }
        .frame(maxWidth: .infinity)
    }
}
