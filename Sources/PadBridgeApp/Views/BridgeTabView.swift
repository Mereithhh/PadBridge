import SwiftUI
import AppKit

struct BridgeTabView: View {
    @ObservedObject var manager: GamepadBridgeManager
    @State private var portInput: String = "26760"

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 12) {
                dsuServerCard
                gameIntegrationsCard
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 12) {
                keyboardMouseCard
                appPrefsCard
            }
            .frame(width: 410)
        }
        .onAppear {
            portInput = String(manager.dsuPort)
            manager.refreshGameTargets()
            manager.refreshAccessibilityStatus()
        }
    }

    // MARK: - DSU 1001 Server Card

    private var dsuServerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "antenna.radiowaves.left.and.right", title: "DSU / Cemuhook 1001 桥接服务", accent: PadTheme.emerald)
                Spacer()
                Text("APP NAP 已禁用 · LATENCY CRITICAL")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(PadTheme.emerald.opacity(0.15))
                    .foregroundStyle(PadTheme.emerald)
                    .clipShape(Capsule())
            }

            HStack(spacing: 12) {
                Toggle("启用 DSU 1001", isOn: Binding(
                    get: { manager.dsuEnabled },
                    set: { manager.toggleDSU($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)

                HStack(spacing: 5) {
                    Text("端口")
                        .font(.system(size: 11))
                        .foregroundStyle(PadTheme.inkSub)
                    TextField("26760", text: $portInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(width: 72)
                }

                Picker("Slot", selection: Binding(
                    get: { Int(manager.dsuSlot) },
                    set: { manager.applyDSUEndpoint(port: manager.dsuPort, slot: UInt8($0)) }
                )) {
                    ForEach(0..<4, id: \.self) { s in
                        Text("Slot \(s)").tag(s)
                    }
                }
                .controlSize(.small)
                .frame(width: 110)

                Button("应用端口") {
                    if let p = UInt16(portInput), p >= 1024 {
                        manager.applyDSUEndpoint(port: p, slot: manager.dsuSlot)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()
            }

            HStack(spacing: 12) {
                statusBox("监听地址", value: "127.0.0.1:\(manager.dsuPort)", color: PadTheme.cyan)
                statusBox("接入客户端", value: "\(manager.dsuStats.activeClients) 个", color: manager.dsuStats.activeClients > 0 ? PadTheme.emerald : PadTheme.inkMuted)
                statusBox("实时发送速率", value: "\(manager.dsuStats.sentHz) pkt/s", color: manager.dsuStats.sentHz > 0 ? PadTheme.emerald : PadTheme.inkSub)
                statusBox("累计发包", value: "\(manager.dsuStats.totalSent)", color: PadTheme.inkSub)
            }
        }
        .tactileCard(accent: manager.dsuStats.activeClients > 0 ? PadTheme.emerald : nil)
    }

    private func statusBox(_ title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9.5)).foregroundStyle(PadTheme.inkMuted)
            Text(value).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PadTheme.recess)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Game & Emulator Auto-Scanner

    private var gameIntegrationsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "gamecontroller.fill", title: "游戏与模拟器一键接入", accent: PadTheme.violet)
                Spacer()
                Button {
                    manager.refreshGameTargets()
                } label: {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                        .font(.system(size: 10.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(manager.gameTargets) { target in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(target.name)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(target.isInstalled ? PadTheme.ink : PadTheme.inkMuted)
                                    if target.isInstalled {
                                        Text("已安装")
                                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(PadTheme.emerald.opacity(0.16))
                                            .foregroundStyle(PadTheme.emerald)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(target.subtitle)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(PadTheme.inkSub)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if target.supportsAutoWrite {
                                Button(target.dsuEnabled ? "已启用 (点此关闭)" : "一键写入 DSU") {
                                    manager.toggleGameTargetDSU(target)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(target.dsuEnabled ? PadTheme.emerald.opacity(0.8) : PadTheme.violet)
                                .controlSize(.small)
                                .disabled(!target.isInstalled)
                            } else {
                                Button("复制地址") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString("127.0.0.1:\(manager.dsuPort)", forType: .string)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(PadTheme.recess)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
        .tactileCard()
    }

    // MARK: - Keyboard & Mouse Virtualizer

    private var keyboardMouseCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "keyboard.fill", title: "手柄 → 键鼠全局映射 (CGEvent)", accent: PadTheme.amber)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { manager.kmEnabled },
                    set: { manager.toggleKeyboardMouse($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            HStack {
                Circle()
                    .fill(manager.accessibilityTrusted ? PadTheme.emerald : PadTheme.amber)
                    .frame(width: 7, height: 7)
                Text(manager.accessibilityTrusted ? "系统辅助功能权限已授予" : "开启此项需授予系统「辅助功能」权限（纯 DSU 游戏无需此权限）")
                    .font(.system(size: 10.5))
                    .foregroundStyle(PadTheme.inkSub)
                Spacer()
                if !manager.accessibilityTrusted {
                    Button("去授权") {
                        KeyboardMouseMapper.requestAccessibilityPrompt()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

            HStack {
                Text("右摇杆鼠标灵敏度")
                    .font(.system(size: 11))
                    .foregroundStyle(PadTheme.inkSub)
                Slider(value: Binding(
                    get: { manager.kmSensitivity },
                    set: { manager.updateKMSensitivity($0) }
                ), in: 4...32, step: 1)
                .controlSize(.small)
                Text("\(Int(manager.kmSensitivity))")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(PadTheme.amber)
                    .frame(width: 24)
            }

            VStack(alignment: .leading, spacing: 4) {
                kmCheatRow("左摇杆 / 十字键", "W A S D / 方向键")
                kmCheatRow("右摇杆", "移动鼠标指针")
                kmCheatRow("RT / LT 扳机", "鼠标左键 / 右键")
                kmCheatRow("A / B / X / Y", "Space / Esc / Return / Tab")
            }
            .padding(9)
            .background(PadTheme.recess)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .tactileCard(accent: manager.kmEnabled ? PadTheme.amber : nil)
    }

    private func kmCheatRow(_ left: String, _ right: String) -> some View {
        HStack {
            Text(left).font(.system(size: 10.5, weight: .medium)).foregroundStyle(PadTheme.inkSub)
            Spacer()
            Text(right).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(PadTheme.ink)
        }
    }

    // MARK: - App Preferences

    private var appPrefsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(icon: "gearshape.2.fill", title: "常驻与系统偏好", accent: PadTheme.cyan)

            Toggle("关闭主窗口后退到菜单栏继续桥接（后台 0% UI 占用）", isOn: Binding(
                get: { manager.closeToMenuBar },
                set: { manager.setCloseToMenuBar($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 11.5))

            Toggle("登录 macOS 时自动启动 PadBridge", isOn: Binding(
                get: { manager.launchAtLogin },
                set: { manager.toggleLaunchAtLogin($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 11.5))

            Spacer()

            HStack {
                Text("PadBridge v1.1.0 · Open Source (MIT)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(PadTheme.inkMuted)
                Spacer()
                Link("GitHub ↗", destination: URL(string: "https://github.com/Mereithhh/PadBridge")!)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(PadTheme.cyan)
            }
        }
        .tactileCard()
    }
}
