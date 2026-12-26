import SwiftUI

enum CockpitTab: String, CaseIterable, Identifiable {
    case monitor = "仪表盘"
    case mapping = "映射"
    case hardware = "硬件 HID"
    case bridge = "输出桥接"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .monitor: return "gauge.with.dots.needle.67percent"
        case .mapping: return "slider.horizontal.3"
        case .hardware: return "cpu"
        case .bridge: return "antenna.radiowaves.left.and.right"
        }
    }
}

struct ContentView: View {
    @ObservedObject var manager: GamepadBridgeManager
    @State private var activeTab: CockpitTab = .monitor

    private var activeAccent: Color {
        switch manager.source {
        case .usbXInput: return PadTheme.cyan
        case .rawHID: return PadTheme.violet
        case .bluetoothGC: return PadTheme.amber
        case .disconnected: return PadTheme.inkMuted
        }
    }

    var body: some View {
        ZStack {
            TelemetryGridBackground()

            VStack(spacing: 12) {
                topStatusBar
                navStrip

                Group {
                    switch activeTab {
                    case .monitor:
                        monitorTab
                    case .mapping:
                        MappingTabView(manager: manager)
                    case .hardware:
                        HardwareTabView(manager: manager)
                    case .bridge:
                        BridgeTabView(manager: manager)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(16)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1120, minHeight: 700)
    }

    // MARK: - Top Hardware Telemetry Bar

    private var topStatusBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(activeAccent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(activeAccent.opacity(0.45), lineWidth: 1))
                        .frame(width: 40, height: 40)
                    Image(systemName: manager.source.isUSB ? "cable.connector.horizontal" : (manager.source.isConnected ? "antenna.radiowaves.left.and.right" : "gamecontroller"))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(activeAccent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(manager.source.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(PadTheme.ink)
                        Text(manager.source.badgeText)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(activeAccent.opacity(0.16))
                            .foregroundStyle(activeAccent)
                            .clipShape(Capsule())
                    }
                    HStack(spacing: 8) {
                        Circle()
                            .fill(manager.dsuStats.running ? (manager.dsuStats.activeClients > 0 ? PadTheme.emerald : PadTheme.cyan) : PadTheme.inkMuted)
                            .frame(width: 6, height: 6)
                        Text(manager.dsuStats.activeClients > 0
                             ? "DSU 1001 已锁频接入 (\(manager.dsuStats.activeClients) 客户端 · \(manager.dsuStats.sentHz) pkt/s)"
                             : (manager.dsuStats.running ? "DSU 1001 就绪 · 127.0.0.1:\(manager.dsuPort) · App Nap 已禁用" : "DSU 服务已暂停"))
                            .font(.system(size: 11))
                            .foregroundStyle(manager.dsuStats.activeClients > 0 ? PadTheme.emerald : PadTheme.inkSub)
                    }
                }
            }

            Spacer()

            HStack(spacing: 8) {
                kpiTile("轮询率", value: String(format: "%.0f Hz", manager.latency.currentHz), color: activeAccent)
                kpiTile("平均间隔", value: manager.latency.avgMs > 0 ? String(format: "%.1f ms", manager.latency.avgMs) : "--", color: manager.latency.avgMs <= 6 ? PadTheme.emerald : PadTheme.amber)
                kpiTile("P95 间隔", value: manager.latency.p95Ms > 0 ? String(format: "%.1f ms", manager.latency.p95Ms) : "--", color: manager.latency.p95Ms <= 10 ? PadTheme.cyan : PadTheme.amber)
                kpiTile("最大尖峰", value: manager.latency.maxMs > 0 ? String(format: "%.1f ms", manager.latency.maxMs) : "--", color: manager.latency.maxMs > 20 ? PadTheme.coral : PadTheme.ink)
            }
        }
        .tactileCard(accent: manager.source.isConnected ? activeAccent : nil, padding: 12)
    }

    private func kpiTile(_ title: String, value: String, color: Color) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(PadTheme.inkMuted)
            Text(value)
                .font(.system(size: 14.5, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
        }
        .frame(width: 84, alignment: .trailing)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PadTheme.recess)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Segmented Navigation + Quick Profile Bar

    private var navStrip: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(CockpitTab.allCases) { tab in
                    let isSel = tab == activeTab
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) { activeTab = tab }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: isSel ? .bold : .medium))
                        }
                        .foregroundStyle(isSel ? .black : PadTheme.inkSub)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSel ? activeAccent : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(PadTheme.surface)
            .overlay(Capsule().stroke(PadTheme.hairline, lineWidth: 1))
            .clipShape(Capsule())

            Spacer()

            // Quick Profile switcher
            Menu {
                ForEach(manager.profiles) { p in
                    Button {
                        manager.selectProfile(p.id)
                    } label: {
                        if p.id == manager.activeProfileID {
                            Label(p.name, systemImage: "checkmark")
                        } else {
                            Text(p.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(PadTheme.violet)
                    Text(manager.activeProfile.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PadTheme.ink)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(PadTheme.inkMuted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PadTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(PadTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            if manager.kmEnabled {
                Text("键鼠映射 ON")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PadTheme.amber.opacity(0.2))
                    .foregroundStyle(PadTheme.amber)
                    .clipShape(Capsule())
            }
        }
    }

    // MARK: - Tab 1: Monitor Cockpit

    private var monitorTab: some View {
        let prof = manager.activeProfile
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                StickRadarView(
                    title: "左摇杆 (L-Stick)",
                    telemetry: manager.leftStick,
                    config: prof.leftStick,
                    rawX: manager.rawSnapshot.lxRaw,
                    rawY: manager.rawSnapshot.lyRaw,
                    pressed: manager.outputSnapshot.buttons.l3,
                    accent: activeAccent
                )
                .frame(width: 248)

                ControllerVisualView(
                    snapshot: manager.outputSnapshot,
                    showSwitchLabels: prof.showSwitchLabels,
                    triggerThreshold: UInt8(clamping: Int(prof.triggerThreshold)),
                    accent: activeAccent
                )
                .frame(maxWidth: .infinity)

                StickRadarView(
                    title: "右摇杆 (R-Stick)",
                    telemetry: manager.rightStick,
                    config: prof.rightStick,
                    rawX: manager.rawSnapshot.rxRaw,
                    rawY: manager.rawSnapshot.ryRaw,
                    pressed: manager.outputSnapshot.buttons.r3,
                    accent: activeAccent
                )
                .frame(width: 248)
            }

            HStack(spacing: 12) {
                LatencyChartView(
                    stats: manager.latency,
                    isUSB: manager.source.isUSB,
                    benchmarks: manager.savedBenchmarks,
                    onSnapshot: { manager.saveLatencyBenchmark() },
                    onReset: { manager.resetTelemetry() }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                quickFooterCard
                    .frame(width: 348)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var quickFooterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "bolt.fill", title: "快速操作 & 报文", accent: PadTheme.emerald)
                Spacer()
                Button("双震测试") {
                    manager.testRumble(left: 220, right: 220, durationMs: 220)
                }
                .buttonStyle(TactilePillButtonStyle(accent: PadTheme.cyan, prominent: true))
                .disabled(!manager.source.isUSB && !manager.hasDualSense)
            }

            if let botw = manager.gameTargets.first(where: { $0.id == "mng-botw" && $0.isInstalled }) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("旷野之息 DSU 1001")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PadTheme.ink)
                        Text(botw.dsuEnabled ? "已接入 127.0.0.1:\(manager.dsuPort)" : "点击一键启用零延迟有线桥接")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(PadTheme.inkSub)
                    }
                    Spacer()
                    Button(botw.dsuEnabled ? "已开启" : "一键开启") {
                        manager.toggleGameTargetDSU(botw)
                    }
                    .buttonStyle(TactilePillButtonStyle(accent: botw.dsuEnabled ? PadTheme.emerald : PadTheme.violet, prominent: true))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(PadTheme.recess)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("RAW HEX (\(manager.rawSnapshot.rawLength)B)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
                    Spacer()
                    Text("PKT #\(manager.latency.totalPackets)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
                }
                Text(manager.rawSnapshot.rawHex)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(PadTheme.cyan)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(PadTheme.recess)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("LIVE TELEMETRY LOG")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(PadTheme.inkMuted)
                ForEach(manager.eventLog.prefix(4)) { entry in
                    HStack(spacing: 6) {
                        Text(entry.timeString)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(PadTheme.inkMuted)
                        Text(entry.message)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(PadTheme.inkSub)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .tactileCard()
    }
}
