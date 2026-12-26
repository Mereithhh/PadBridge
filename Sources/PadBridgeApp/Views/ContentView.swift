import SwiftUI

enum CockpitTab: String, CaseIterable, Identifiable {
    case monitor = "总览"
    case mapping = "映射"
    case hardware = "硬件 & 背键"
    case bridge = "输出桥接"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .monitor: return "gamecontroller.fill"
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
        case .usbXInput: return PadTheme.cyan      // Xbox Emerald
        case .rawHID: return PadTheme.violet
        case .bluetoothGC: return PadTheme.amber
        case .disconnected: return PadTheme.inkMuted
        }
    }

    var body: some View {
        ZStack {
            TelemetryGridBackground()

            VStack(spacing: 12) {
                topHeaderBar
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
        .frame(minWidth: 1140, minHeight: 720)
    }

    // MARK: - Clean Unified Studio Header

    private var topHeaderBar: some View {
        HStack(spacing: 14) {
            // Left: Device Identity & Connection Dot
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(activeAccent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(activeAccent.opacity(0.35), lineWidth: 1))
                        .frame(width: 36, height: 36)
                    Image(systemName: manager.source.isUSB ? "cable.connector.horizontal" : "gamecontroller.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(activeAccent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(manager.source.title)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(PadTheme.ink)
                        Text(manager.source.badgeText)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(activeAccent.opacity(0.15))
                            .foregroundStyle(activeAccent)
                            .clipShape(Capsule())
                    }
                    HStack(spacing: 6) {
                        Circle()
                            .fill(manager.dsuStats.running ? (manager.dsuStats.activeClients > 0 ? PadTheme.emerald : PadTheme.inkSub) : PadTheme.inkMuted)
                            .frame(width: 6, height: 6)
                        Text(manager.dsuStats.activeClients > 0
                             ? "DSU 1001 已锁频 · \(manager.dsuStats.sentHz) pkt/s"
                             : "DSU 1001 · 127.0.0.1:\(manager.dsuPort)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(manager.dsuStats.activeClients > 0 ? PadTheme.emerald : PadTheme.inkSub)
                    }
                }
            }

            Spacer()

            // Center: Floating Segmented Tabs
            HStack(spacing: 3) {
                ForEach(CockpitTab.allCases) { tab in
                    let isSel = tab == activeTab
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) { activeTab = tab }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: isSel ? .semibold : .medium))
                        }
                        .foregroundStyle(isSel ? .black : PadTheme.inkSub)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(isSel ? PadTheme.ink : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(PadTheme.recess)
            .overlay(Capsule().stroke(PadTheme.hairline, lineWidth: 1))
            .clipShape(Capsule())

            Spacer()

            // Right: Live Hz Pill + Profile Menu
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Text(String(format: "%.0f Hz", manager.latency.currentHz))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(activeAccent)
                    Text("·")
                        .foregroundStyle(PadTheme.inkMuted)
                    Text(manager.latency.avgMs > 0 ? String(format: "%.1fms", manager.latency.avgMs) : "--")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(PadTheme.inkSub)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PadTheme.recess)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(PadTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Menu {
                    ForEach(manager.profiles) { p in
                        Button { manager.selectProfile(p.id) } label: {
                            if p.id == manager.activeProfileID {
                                Label(p.name, systemImage: "checkmark")
                            } else {
                                Text(p.name)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(manager.activeProfile.name)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PadTheme.ink)
                            .lineLimit(1)
                            .frame(maxWidth: 165, alignment: .trailing)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(PadTheme.inkMuted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PadTheme.surfaceHi)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(PadTheme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .tactileCard(padding: 11)
    }

    // MARK: - Tab 1: Hero Controller + Clean Side Circularity & Bottom Telemetry

    private var monitorTab: some View {
        let prof = manager.activeProfile
        let caps = manager.capabilities

        return VStack(spacing: 12) {
            // Hero Row: Sleek Side Stick Scopes + Sculpted Telescopic Xbox Controller Centerpiece
            HStack(spacing: 12) {
                StickRadarView(
                    title: "左摇杆",
                    telemetry: manager.leftStick,
                    config: prof.leftStick,
                    rawX: manager.rawSnapshot.lxRaw,
                    rawY: manager.rawSnapshot.lyRaw,
                    pressed: manager.outputSnapshot.buttons.l3,
                    accent: activeAccent
                )
                .frame(width: 208)

                ControllerVisualView(
                    snapshot: manager.outputSnapshot,
                    capabilities: caps,
                    showSwitchLabels: prof.showSwitchLabels,
                    triggerThreshold: UInt8(clamping: Int(prof.triggerThreshold)),
                    accent: activeAccent,
                    onSelectPaddlesInfo: {
                        withAnimation(.easeOut(duration: 0.14)) { activeTab = .hardware }
                    }
                )
                .frame(maxWidth: .infinity)

                StickRadarView(
                    title: "右摇杆",
                    telemetry: manager.rightStick,
                    config: prof.rightStick,
                    rawX: manager.rawSnapshot.rxRaw,
                    rawY: manager.rawSnapshot.ryRaw,
                    pressed: manager.outputSnapshot.buttons.r3,
                    accent: activeAccent
                )
                .frame(width: 208)
            }

            // Bottom Row: Minimalist Latency Oscilloscope + Hardware-Accurate Quick Status
            HStack(spacing: 12) {
                LatencyChartView(
                    stats: manager.latency,
                    isUSB: manager.source.isUSB,
                    benchmarks: manager.savedBenchmarks,
                    onSnapshot: { manager.saveLatencyBenchmark() },
                    onReset: { manager.resetTelemetry() }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                quickStatusCard(caps: caps)
                    .frame(width: 368)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func quickStatusCard(caps: HardwareCapabilities) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "wrench.and.screwdriver.fill", title: "设备状态与背键", accent: activeAccent)
                Spacer()
                if caps.hasRumble {
                    Button("震动测试") {
                        manager.testRumble(left: 220, right: 220, durationMs: 220)
                    }
                    .buttonStyle(TactilePillButtonStyle(accent: activeAccent, prominent: true))
                } else {
                    Text("轻量拉伸机型 · 无马达")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.06))
                        .foregroundStyle(PadTheme.inkSub)
                        .clipShape(Capsule())
                }
            }

            // P1 / P2 On-board Back Paddle Guide (for 8BitDo Ultimate Mobile Xbox)
            if caps.hasBackPaddlesP1P2 {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("P1 / P2 背键（手柄板载映射）")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PadTheme.ink)
                        Spacer()
                        Button("详情") {
                            withAnimation(.easeOut(duration: 0.14)) { activeTab = .hardware }
                        }
                        .buttonStyle(TactilePillButtonStyle())
                    }
                    Text("绑定：按住目标键 + 按 P1/P2   ·   清除：按住 P1/P2 + 按 ★")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PadTheme.inkSub)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(PadTheme.recess)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            // BotW one-click DSU pill if present
            if let botw = manager.gameTargets.first(where: { $0.id == "mng-botw" && $0.isInstalled }) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("旷野之息 DSU 1001")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PadTheme.ink)
                        Text(botw.dsuEnabled ? "已接入 127.0.0.1:\(manager.dsuPort)" : "未开启 DSU")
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
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            // Compact Raw Hex + Telemetry line
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("USB RAW (\(manager.rawSnapshot.rawLength)B)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
                    Spacer()
                    Text("PKT #\(manager.latency.totalPackets)")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
                }
                Text(manager.rawSnapshot.rawHex)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(activeAccent)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PadTheme.recess)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            Spacer(minLength: 0)
        }
        .tactileCard()
    }
}
