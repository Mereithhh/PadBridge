import SwiftUI
import AppKit

@main
struct PadBridgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var manager = GamepadBridgeManager()
    @Environment(\.openWindow) private var openWindow

    init() {
        if let idx = CommandLine.arguments.firstIndex(of: "--render-preview"),
           idx + 1 < CommandLine.arguments.count {
            let outPath = CommandLine.arguments[idx + 1]
            let _ = NSApplication.shared
            MainActor.assumeIsolated {
                PreviewExporter.exportDashboard(to: outPath)
            }
            exit(0)
        }
    }

    var body: some Scene {
        Window("PadBridge", id: "main") {
            ContentView(manager: manager)
                .onAppear {
                    appDelegate.manager = manager
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1160, height: 760)

        MenuBarExtra {
            menuBarContent
        } label: {
            HStack(spacing: 4) {
                Image(systemName: manager.source.isConnected ? "gamecontroller.fill" : "gamecontroller")
                if manager.dsuStats.activeClients > 0 {
                    Text("\(manager.dsuStats.sentHz)")
                        .font(.system(size: 10, design: .monospaced))
                }
            }
        }
    }

    @ViewBuilder
    private var menuBarContent: some View {
        Text(manager.source.isConnected ? "\(manager.source.title) (\(manager.source.shortTransportTag))" : "PadBridge · 等待手柄接入")
            .font(.headline)

        if manager.dsuStats.running {
            Text(manager.dsuStats.activeClients > 0
                 ? "DSU 1001: 已接入 \(manager.dsuStats.activeClients) 客户端 (\(manager.dsuStats.sentHz) pkt/s)"
                 : "DSU 1001: 监听 127.0.0.1:\(manager.dsuPort)")
        } else {
            Text("DSU 1001: 已暂停")
        }

        Divider()

        Menu("切换映射方案：\(manager.activeProfile.name)") {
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
        }

        Button(manager.dsuEnabled ? "暂停 DSU 1001 桥接" : "启用 DSU 1001 桥接") {
            manager.toggleDSU(!manager.dsuEnabled)
        }

        Button(manager.kmEnabled ? "关闭键鼠全局映射" : "开启键鼠全局映射") {
            manager.toggleKeyboardMouse(!manager.kmEnabled)
        }

        Divider()

        Button("打开 PadBridge 监测台") {
            openWindow(id: "main")
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            for win in NSApp.windows where win.title == "PadBridge" {
                win.makeKeyAndOrderFront(nil)
            }
        }
        .keyboardShortcut("o")

        Button("退出 PadBridge") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var manager: GamepadBridgeManager?
    private var latencyActivity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Strictly prevent macOS App Nap & timer coalescing so background DSU bridge stays ~8ms rock-solid
        latencyActivity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Real-time USB XInput & HID to DSU 1001 gamepad bridge"
        )
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for win in sender.windows {
                win.makeKeyAndOrderFront(nil)
            }
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Stay alive in the menu bar when closeToMenuBar is enabled
        if let mgr = manager, mgr.closeToMenuBar {
            return false
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let act = latencyActivity {
            ProcessInfo.processInfo.endActivity(act)
            latencyActivity = nil
        }
    }
}
