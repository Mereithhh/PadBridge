import SwiftUI

struct ControllerVisualView: View {
    let snapshot: GamepadSnapshot
    let showSwitchLabels: Bool
    let triggerThreshold: UInt8
    let accent: Color

    var body: some View {
        VStack(spacing: 12) {
            // Triggers & Bumpers top bar
            HStack(spacing: 12) {
                TriggerMeter(
                    label: showSwitchLabels ? "ZL · LT" : "LT",
                    value: snapshot.lt,
                    threshold: triggerThreshold,
                    accent: accent
                )
                BumperPill(label: showSwitchLabels ? "L" : "LB", pressed: snapshot.buttons.lb, accent: accent)
                Spacer(minLength: 4)
                BumperPill(label: showSwitchLabels ? "R" : "RB", pressed: snapshot.buttons.rb, accent: accent)
                TriggerMeter(
                    label: showSwitchLabels ? "ZR · RT" : "RT",
                    value: snapshot.rt,
                    threshold: triggerThreshold,
                    accent: accent
                )
            }

            // Sculpted tactile controller chassis
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [PadTheme.surfaceHi, PadTheme.recess],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(snapshot.connected ? accent.opacity(0.32) : PadTheme.hairline, lineWidth: 1.2)
                    )

                HStack(spacing: 16) {
                    VStack(spacing: 14) {
                        MiniStickIndicator(label: "L3", x: snapshot.lx, y: snapshot.ly, pressed: snapshot.buttons.l3, accent: accent)
                        DPadView(buttons: snapshot.buttons, accent: accent)
                    }
                    .frame(width: 108)

                    VStack(spacing: 14) {
                        HStack(spacing: 14) {
                            SmallSystemButton(label: showSwitchLabels ? "−" : "VIEW", pressed: snapshot.buttons.back, accent: accent)
                            GuideButton(pressed: snapshot.buttons.guide, connected: snapshot.connected, accent: accent)
                            SmallSystemButton(label: showSwitchLabels ? "+" : "MENU", pressed: snapshot.buttons.start, accent: accent)
                        }
                        VStack(spacing: 3) {
                            Text(showSwitchLabels ? "SWITCH POSITION MAP" : "XBOX LABEL MAP")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .tracking(0.8)
                                .foregroundStyle(PadTheme.inkMuted)
                            Text(snapshot.buttons.activeNames.isEmpty ? "等待按键输入..." : snapshot.buttons.activeNames.joined(separator: " · "))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(snapshot.buttons.activeNames.isEmpty ? PadTheme.inkSub : accent)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: 185)
                    }

                    VStack(spacing: 14) {
                        FaceButtonsView(buttons: snapshot.buttons, showSwitchLabels: showSwitchLabels, accent: accent)
                        MiniStickIndicator(label: "R3", x: snapshot.rx, y: snapshot.ry, pressed: snapshot.buttons.r3, accent: accent)
                    }
                    .frame(width: 108)
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 14)
            }
            .frame(height: 194)
        }
        .tactileCard()
    }
}

private struct TriggerMeter: View {
    let label: String
    let value: UInt8
    let threshold: UInt8
    let accent: Color

    var body: some View {
        let pct = Double(value) / 255.0
        let active = value >= threshold
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(active ? accent : PadTheme.inkSub)
                Spacer()
                Text(String(format: "%3d", value))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(active ? PadTheme.ink : PadTheme.inkMuted)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.07))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.75), active ? PadTheme.emerald : accent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * pct))
                        .shadow(color: accent.opacity(active ? 0.55 : 0), radius: 5)

                    let tx = geo.size.width * (Double(threshold) / 255.0)
                    Rectangle()
                        .fill(Color.white.opacity(0.5))
                        .frame(width: 1.2)
                        .offset(x: tx)
                }
            }
            .frame(height: 10)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct BumperPill: View {
    let label: String
    let pressed: Bool
    let accent: Color

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(pressed ? .black : PadTheme.inkSub)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(pressed ? accent : Color.white.opacity(0.06))
                    .overlay(Capsule().stroke(pressed ? accent : PadTheme.specular, lineWidth: 1))
            )
            .shadow(color: pressed ? accent.opacity(0.75) : .clear, radius: 8)
    }
}

private struct FaceButtonsView: View {
    let buttons: PadButtons
    let showSwitchLabels: Bool
    let accent: Color

    var body: some View {
        ZStack {
            FaceCap(primary: showSwitchLabels ? "X" : "Y", secondary: showSwitchLabels ? "Y" : nil, pressed: buttons.y, color: PadTheme.amber)
                .offset(y: -27)
            FaceCap(primary: showSwitchLabels ? "B" : "A", secondary: showSwitchLabels ? "A" : nil, pressed: buttons.a, color: PadTheme.emerald)
                .offset(y: 27)
            FaceCap(primary: showSwitchLabels ? "Y" : "X", secondary: showSwitchLabels ? "X" : nil, pressed: buttons.x, color: accent)
                .offset(x: -27)
            FaceCap(primary: showSwitchLabels ? "A" : "B", secondary: showSwitchLabels ? "B" : nil, pressed: buttons.b, color: PadTheme.coral)
                .offset(x: 27)
        }
        .frame(width: 88, height: 88)
    }
}

private struct FaceCap: View {
    let primary: String
    let secondary: String?
    let pressed: Bool
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(pressed ? color : Color.white.opacity(0.06))
                .overlay(Circle().stroke(pressed ? color : color.opacity(0.45), lineWidth: 1.4))
                .shadow(color: pressed ? color.opacity(0.85) : .clear, radius: 10)
            VStack(spacing: -2) {
                Text(primary)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(pressed ? .black : PadTheme.ink)
                if let sec = secondary {
                    Text(sec)
                        .font(.system(size: 7, weight: .semibold, design: .monospaced))
                        .foregroundStyle(pressed ? .black.opacity(0.7) : PadTheme.inkMuted)
                }
            }
        }
        .frame(width: 30, height: 30)
        .scaleEffect(pressed ? 0.92 : 1.0)
    }
}

private struct DPadView: View {
    let buttons: PadButtons
    let accent: Color

    var body: some View {
        ZStack {
            dpadArm(pressed: buttons.dpadUp).frame(width: 20, height: 24).offset(y: -20)
            dpadArm(pressed: buttons.dpadDown).frame(width: 20, height: 24).offset(y: 20)
            dpadArm(pressed: buttons.dpadLeft).frame(width: 24, height: 20).offset(x: -20)
            dpadArm(pressed: buttons.dpadRight).frame(width: 24, height: 20).offset(x: 20)
            Circle().fill(Color.white.opacity(0.08)).frame(width: 16, height: 16)
        }
        .frame(width: 68, height: 68)
    }

    private func dpadArm(pressed: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(pressed ? accent : Color.white.opacity(0.07))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(pressed ? accent : PadTheme.specular, lineWidth: 1))
            .shadow(color: pressed ? accent.opacity(0.75) : .clear, radius: 6)
    }
}

private struct MiniStickIndicator: View {
    let label: String
    let x: Double
    let y: Double
    let pressed: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.04))
                .overlay(Circle().stroke(pressed ? PadTheme.coral : PadTheme.specular, lineWidth: 1.2))
                .frame(width: 48, height: 48)
            Circle()
                .fill(pressed ? PadTheme.coral : accent.opacity(0.85))
                .frame(width: 20, height: 20)
                .overlay(
                    Text(label)
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                )
                .offset(x: x * 13, y: -y * 13)
                .shadow(color: (pressed ? PadTheme.coral : accent).opacity(0.6), radius: 5)
        }
    }
}

private struct SmallSystemButton: View {
    let label: String
    let pressed: Bool
    let accent: Color

    var body: some View {
        Text(label)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(pressed ? .black : PadTheme.inkSub)
            .frame(width: 36, height: 22)
            .background(
                Capsule()
                    .fill(pressed ? accent : Color.white.opacity(0.06))
                    .overlay(Capsule().stroke(pressed ? accent : PadTheme.specular, lineWidth: 1))
            )
            .shadow(color: pressed ? accent.opacity(0.7) : .clear, radius: 6)
    }
}

private struct GuideButton: View {
    let pressed: Bool
    let connected: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(pressed ? accent : (connected ? accent.opacity(0.14) : Color.white.opacity(0.05)))
                .overlay(Circle().stroke(connected ? accent : PadTheme.specular, lineWidth: 1.5))
                .shadow(color: connected ? accent.opacity(pressed ? 0.9 : 0.4) : .clear, radius: pressed ? 12 : 6)
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 13))
                .foregroundStyle(pressed ? .black : (connected ? accent : PadTheme.inkMuted))
        }
        .frame(width: 36, height: 36)
    }
}
