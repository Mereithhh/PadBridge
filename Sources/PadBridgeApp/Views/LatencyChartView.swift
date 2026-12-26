import SwiftUI

struct LatencyChartView: View {
    let stats: LatencyStats
    let isUSB: Bool
    let benchmarks: [LatencySnapshot]
    let onSnapshot: () -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionHeaderLabel(
                    icon: "waveform.path.ecg",
                    title: "实时包间隔示波器 (ms)",
                    accent: isUSB ? PadTheme.cyan : PadTheme.amber
                )
                Spacer()
                HStack(spacing: 10) {
                    legendDot(color: PadTheme.cyan, label: "4ms (250Hz)")
                    legendDot(color: PadTheme.emerald, label: "8ms")
                    legendDot(color: PadTheme.coral, label: ">20ms 尖峰")
                }
                Button(action: onSnapshot) {
                    Label("记录对比快照", systemImage: "camera.metering.spot")
                }
                .buttonStyle(TactilePillButtonStyle(accent: PadTheme.cyan))
                .disabled(stats.avgMs <= 0)

                Button(action: onReset) {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(TactilePillButtonStyle())
                .help("清空波形与摇杆轨迹")
            }

            Canvas { ctx, size in
                let maxScaleMs = max(24.0, min(60.0, (stats.maxMs * 1.15).rounded(.up)))
                let h = size.height
                let w = size.width

                for (ms, label) in [(4.0, "4ms"), (8.0, "8ms"), (16.6, "16.6ms")] {
                    guard ms < maxScaleMs else { continue }
                    let y = h - CGFloat(ms / maxScaleMs) * (h - 14) - 8
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: w, y: y))
                    ctx.stroke(line, with: .color(.white.opacity(0.10)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 4]))
                    ctx.draw(
                        Text(label).font(.system(size: 9, design: .monospaced)).foregroundStyle(PadTheme.inkMuted),
                        at: CGPoint(x: w - 24, y: max(8, y - 7))
                    )
                }

                let samples = stats.recentIntervalsMs
                guard samples.count >= 2 else {
                    ctx.draw(
                        Text("转动摇杆或按下按键，实时绘制有线/蓝牙底层发包间隔波形")
                            .font(.system(size: 11))
                            .foregroundStyle(PadTheme.inkMuted),
                        at: CGPoint(x: w / 2, y: h / 2)
                    )
                    return
                }

                let stepX = w / CGFloat(max(1, samples.count - 1))
                var strokePath = Path()
                var fillPath = Path()

                for (i, val) in samples.enumerated() {
                    let clamped = min(maxScaleMs, max(0, val))
                    let x = CGFloat(i) * stepX
                    let y = h - CGFloat(clamped / maxScaleMs) * (h - 14) - 8
                    let pt = CGPoint(x: x, y: y)
                    if i == 0 {
                        strokePath.move(to: pt)
                        fillPath.move(to: CGPoint(x: x, y: h))
                        fillPath.addLine(to: pt)
                    } else {
                        strokePath.addLine(to: pt)
                        fillPath.addLine(to: pt)
                    }
                }
                fillPath.addLine(to: CGPoint(x: CGFloat(samples.count - 1) * stepX, y: h))
                fillPath.closeSubpath()

                let baseColor = isUSB ? PadTheme.cyan : PadTheme.amber
                ctx.fill(
                    fillPath,
                    with: .linearGradient(
                        Gradient(colors: [baseColor.opacity(0.28), baseColor.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: h)
                    )
                )
                ctx.stroke(strokePath, with: .color(baseColor), lineWidth: 1.6)

                for (i, val) in samples.enumerated() where val > 16.0 {
                    let clamped = min(maxScaleMs, val)
                    let x = CGFloat(i) * stepX
                    let y = h - CGFloat(clamped / maxScaleMs) * (h - 6) - 3
                    let dot = CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)
                    ctx.fill(Path(ellipseIn: dot), with: .color(val > 20 ? PadTheme.coral : PadTheme.amber))
                }
            }
            .frame(maxHeight: .infinity)
            .frame(minHeight: 150)
            .background(PadTheme.recess)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            if !benchmarks.isEmpty {
                HStack(spacing: 8) {
                    Text("对比快照")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PadTheme.inkMuted)
                    ForEach(benchmarks.prefix(3)) { b in
                        HStack(spacing: 5) {
                            Text(b.transport)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(b.transport == "USB" ? PadTheme.cyan : PadTheme.amber)
                            Text(String(format: "%.1fms / P95 %.1fms", b.avgMs, b.p95Ms))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(PadTheme.inkSub)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Capsule())
                    }
                    Spacer()
                }
            }
        }
        .tactileCard()
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(PadTheme.inkSub)
        }
    }
}
