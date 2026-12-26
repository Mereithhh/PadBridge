import SwiftUI

struct StickRadarView: View {
    let title: String
    let telemetry: StickTelemetry
    let config: StickConfig
    let rawX: Int16
    let rawY: Int16
    let pressed: Bool
    let accent: Color

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(pressed ? PadTheme.coral : accent)
                        .frame(width: 7, height: 7)
                        .shadow(color: (pressed ? PadTheme.coral : accent).opacity(0.85), radius: 4)
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PadTheme.ink)
                }
                Spacer()
                if pressed {
                    Text("CLICK")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PadTheme.coral.opacity(0.22))
                        .foregroundStyle(PadTheme.coral)
                        .clipShape(Capsule())
                } else {
                    Text(config.curve.label)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
                }
            }

            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) * 0.44

                // Bounding square
                let sq = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                ctx.stroke(Path(sq), with: .color(.white.opacity(0.05)), lineWidth: 1)

                // Outer 100% & 50% rings
                for (scale, opacity) in [(1.0, 0.22), (0.5, 0.10)] {
                    let r = radius * scale
                    let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)), lineWidth: scale == 1.0 ? 1.2 : 0.8)
                }

                // Active inner deadzone ring
                if config.innerDeadzone > 0.005 {
                    let dr = radius * config.innerDeadzone
                    let dRect = CGRect(x: center.x - dr, y: center.y - dr, width: dr * 2, height: dr * 2)
                    ctx.fill(Path(ellipseIn: dRect), with: .color(PadTheme.violet.opacity(0.14)))
                    ctx.stroke(Path(ellipseIn: dRect), with: .color(PadTheme.violet.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                }

                // Crosshairs
                var cross = Path()
                cross.move(to: CGPoint(x: center.x - radius, y: center.y))
                cross.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                cross.move(to: CGPoint(x: center.x, y: center.y - radius))
                cross.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                ctx.stroke(cross, with: .color(.white.opacity(0.09)), lineWidth: 0.8)

                // 72-sector polar max-reach polygon (Circularity)
                let count = StickTelemetry.sectorCount
                var poly = Path()
                var hasAny = false
                for i in 0..<count {
                    let rVal = telemetry.sectorMaxRadius[i]
                    if rVal > 0.05 {
                        let angle = (Double(i) + 0.5) / Double(count) * 2.0 * .pi
                        let px = center.x + cos(angle) * radius * min(1.15, rVal)
                        let py = center.y - sin(angle) * radius * min(1.15, rVal)
                        let pt = CGPoint(x: px, y: py)
                        if !hasAny { poly.move(to: pt); hasAny = true }
                        else { poly.addLine(to: pt) }
                    }
                }
                if hasAny && telemetry.coveragePct >= 15 {
                    if telemetry.coveragePct > 85 { poly.closeSubpath() }
                    ctx.fill(poly, with: .color(accent.opacity(0.12)))
                    ctx.stroke(poly, with: .color(accent.opacity(0.55)), lineWidth: 1.5)
                }

                // Neon trail
                if telemetry.trail.count >= 2 {
                    let total = telemetry.trail.count
                    for idx in 1..<total {
                        let p0 = telemetry.trail[idx - 1]
                        let p1 = telemetry.trail[idx]
                        let alpha = Double(idx) / Double(total) * 0.65
                        var seg = Path()
                        seg.move(to: CGPoint(x: center.x + p0.x * radius, y: center.y - p0.y * radius))
                        seg.addLine(to: CGPoint(x: center.x + p1.x * radius, y: center.y - p1.y * radius))
                        ctx.stroke(seg, with: .color(accent.opacity(alpha)), lineWidth: 2)
                    }
                }

                // Live vector & glowing cursor
                let curX = center.x + telemetry.current.x * radius
                let curY = center.y - telemetry.current.y * radius
                var vec = Path()
                vec.move(to: center)
                vec.addLine(to: CGPoint(x: curX, y: curY))
                ctx.stroke(vec, with: .color(accent.opacity(0.85)), lineWidth: 1.8)

                let glowRect = CGRect(x: curX - 9, y: curY - 9, width: 18, height: 18)
                ctx.fill(Path(ellipseIn: glowRect), with: .color(accent.opacity(0.28)))
                let dotRect = CGRect(x: curX - 4.5, y: curY - 4.5, width: 9, height: 9)
                ctx.fill(Path(ellipseIn: dotRect), with: .color(pressed ? PadTheme.coral : accent))
                ctx.stroke(Path(ellipseIn: dotRect), with: .color(.white.opacity(0.9)), lineWidth: 1.2)
            }
            .frame(height: 156)

            VStack(spacing: 4) {
                HStack {
                    Text(String(format: "X %+.3f  Y %+.3f", telemetry.current.x, telemetry.current.y))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(PadTheme.ink)
                    Spacer()
                    Text(String(format: "DZ %.0f%%", config.innerDeadzone * 100))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PadTheme.violet)
                }
                HStack {
                    Text("圆度误差")
                        .font(.system(size: 10))
                        .foregroundStyle(PadTheme.inkSub)
                    Spacer()
                    if let err = telemetry.circularityErrorPct {
                        Text(String(format: "%.1f%% (%.0f%% 覆盖)", err, telemetry.coveragePct))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(err < 8 ? PadTheme.emerald : (err < 14 ? PadTheme.amber : PadTheme.coral))
                    } else {
                        Text(String(format: "RAW %d,%d", rawX, rawY))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(PadTheme.inkMuted)
                    }
                }
            }
        }
        .tactileCard(accent: pressed ? PadTheme.coral : nil)
    }
}
