import SwiftUI
import AppKit

@MainActor
enum PreviewExporter {
    static func exportDashboard(to path: String) {
        let mgr = GamepadBridgeManager(previewMode: true)
        mgr.source = .usbXInput(vid: 0x2DC8, pid: 0x3106, name: "8BitDo Ultimate MGX", nominalIntervalMs: 4)

        var snap = GamepadSnapshot()
        snap.connected = true
        snap.buttons.b = true
        snap.buttons.rb = true
        snap.buttons.dpadRight = true
        snap.lt = 168
        snap.rt = 235
        snap.lxRaw = 21800
        snap.lyRaw = 16400
        snap.rxRaw = -14200
        snap.ryRaw = 19600
        snap.rawLength = 20
        snap.rawHex = "00 14 08 22 A8 EB 28 55 10 40 88 C8 90 4C 00 00 00 00 00 00"
        mgr.rawSnapshot = snap
        mgr.outputSnapshot = snap

        // Populate realistic circularity sweep + trails
        var ls = StickTelemetry()
        var rs = StickTelemetry()
        for i in 0..<72 {
            let a = Double(i) / 72.0 * 2.0 * .pi
            let rL = 0.99 + 0.03 * sin(a * 4.0)
            let rR = 0.98 + 0.04 * cos(a * 4.0 + 0.6)
            ls.push(x: cos(a) * rL, y: sin(a) * rL)
            rs.push(x: cos(a) * rR, y: sin(a) * rR)
        }
        for i in 0..<28 {
            let t = Double(i) / 27.0
            ls.push(x: 0.2 + t * 0.46, y: -0.15 + t * 0.65)
            rs.push(x: 0.1 - t * 0.53, y: 0.1 + t * 0.50)
        }
        mgr.leftStick = ls
        mgr.rightStick = rs

        // Populate crisp 250Hz / 4.0ms USB polling waveform
        var lat = LatencyStats()
        var samples: [Double] = []
        for i in 0..<140 {
            let base = 3.92 + 0.18 * sin(Double(i) * 0.37)
            let bump: Double = (i % 29 == 0) ? 0.35 : 0.0
            samples.append(base + bump)
        }
        lat.recentIntervalsMs = samples
        lat.currentHz = 250
        lat.avgMs = 4.01
        lat.p95Ms = 4.21
        lat.maxMs = 4.46
        lat.jitterMs = 0.11
        lat.totalPackets = 18420
        mgr.latency = lat

        mgr.savedBenchmarks = [
            LatencySnapshot(label: "8BitDo · USB", transport: "USB", hz: 250, avgMs: 4.0, p95Ms: 4.2, maxMs: 4.5, jitterMs: 0.1),
            LatencySnapshot(label: "8BitDo · BLE", transport: "BLE", hz: 82, avgMs: 14.8, p95Ms: 28.4, maxMs: 46.2, jitterMs: 7.3)
        ]

        mgr.dsuStats = DSUServerStats(
            running: true,
            port: 26760,
            slot: 0,
            activeClients: 1,
            sentHz: 250,
            totalSent: 42910,
            lastError: nil,
            clientEndpoints: ["127.0.0.1:54102"]
        )
        mgr.gameTargets = [
            GameIntegrationTarget(
                id: "mng-botw",
                name: "塞尔达传说：旷野之息 (MacNativeGames)",
                subtitle: "支持一键读写 DSU 配置",
                configDir: URL(fileURLWithPath: "/tmp"),
                supportsAutoWrite: true,
                isInstalled: true,
                dsuEnabled: true
            )
        ]
        mgr.eventLog = [
            EventLogEntry(timeString: "02:41:12.408", message: "DSU 1001 已锁频接入 · 250 pkt/s (App Nap 禁用)"),
            EventLogEntry(timeString: "02:41:10.192", message: "输出: B/East + RB + →"),
            EventLogEntry(timeString: "02:41:08.004", message: "USB XInput 已接入：8BitDo Ultimate MGX (4ms)")
        ]

        let size = CGSize(width: 1160, height: 720)
        let view = ContentView(manager: mgr)
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .dark)

        // Use offscreen NSHostingView so native controls (Menu, Picker, shadows) rasterize 100% cleanly!
        let hosting = NSHostingView(rootView: view)
        hosting.frame = CGRect(origin: .zero, size: size)
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.layoutSubtreeIfNeeded()

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * 2),
            pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
