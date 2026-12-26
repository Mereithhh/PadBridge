import Foundation

enum ControllerFormFactor: String, CaseIterable, Identifiable {
    case auto = "自动识别"
    case telescopicXbox = "拉伸手柄 (Xbox Mobile)"
    case standard = "标准手柄"

    var id: String { rawValue }
}

struct HardwareCapabilities: Equatable {
    var formFactor: ControllerFormFactor = .standard
    var hasRumble: Bool = true
    var hasGyro: Bool = false
    var hasBackPaddlesP1P2: Bool = false
    var hardwareNote: String = ""

    static func detect(source: InputSourceKind, hasDualSense: Bool) -> HardwareCapabilities {
        switch source {
        case .usbXInput(let vid, let pid, let name, _):
            let lower = name.lowercased()
            // 8BitDo Ultimate Mobile Gaming Controller (Xbox Edition 80LA / 80LB): telescopic, no rumble motors, on-board P1/P2
            if (vid == 0x2DC8 && (pid == 0x3106 || pid == 0x200B)) || lower.contains("mgx") || lower.contains("mobile") {
                return HardwareCapabilities(
                    formFactor: .telescopicXbox,
                    hasRumble: false,
                    hasGyro: false,
                    hasBackPaddlesP1P2: true,
                    hardwareNote: "8BitDo 猎户座 Xbox 联名拉伸版（80LA）机身无内置震动马达与陀螺仪；P1/P2 为板载硬件映射背键。"
                )
            }
            return HardwareCapabilities(
                formFactor: .standard,
                hasRumble: true,
                hasGyro: false,
                hasBackPaddlesP1P2: false,
                hardwareNote: "标准有线 USB XInput 设备，支持双马达震动与 250Hz 直读。"
            )
        case .bluetoothGC(let name):
            let lower = name.lowercased()
            if lower.contains("mgx") || lower.contains("mobile") {
                return HardwareCapabilities(
                    formFactor: .telescopicXbox,
                    hasRumble: false,
                    hasGyro: false,
                    hasBackPaddlesP1P2: true,
                    hardwareNote: "8BitDo 猎户座 Xbox 联名拉伸版（BLE 模式），机身无内置马达；推荐改用 Type-C 有线获 4ms 零抖动体验。"
                )
            }
            return HardwareCapabilities(
                formFactor: .standard,
                hasRumble: hasDualSense,
                hasGyro: hasDualSense,
                hasBackPaddlesP1P2: false,
                hardwareNote: hasDualSense ? "DualSense 支持灯条、自适应扳机与 6 轴体感。" : "通过 Apple GameController 接入。"
            )
        case .rawHID(_, _, _, _):
            return HardwareCapabilities(
                formFactor: .standard,
                hasRumble: hasDualSense,
                hasGyro: false,
                hasBackPaddlesP1P2: false,
                hardwareNote: "通过 IOHIDManager 通用直读接入。"
            )
        case .disconnected:
            return HardwareCapabilities(
                formFactor: .telescopicXbox,
                hasRumble: false,
                hasGyro: false,
                hasBackPaddlesP1P2: true,
                hardwareNote: "插入 Type-C 数据线即可自动接管有线手柄。"
            )
        }
    }
}

enum InputSourceKind: Equatable {
    case disconnected
    case usbXInput(vid: UInt16, pid: UInt16, name: String, nominalIntervalMs: UInt8)
    case rawHID(vid: UInt16, pid: UInt16, name: String, transport: String)
    case bluetoothGC(name: String)

    var title: String {
        switch self {
        case .disconnected: return "等待手柄接入"
        case .usbXInput(_, _, let name, _): return name
        case .rawHID(_, _, let name, _): return name
        case .bluetoothGC(let name): return name
        }
    }

    var badgeText: String {
        switch self {
        case .disconnected: return "STANDBY"
        case .usbXInput(let vid, let pid, _, let ms):
            let hz = ms > 0 ? Int(round(1000.0 / Double(ms))) : 250
            return String(format: "USB %dHz · %04X:%04X", hz, vid, pid)
        case .rawHID(let vid, let pid, _, let transport):
            return String(format: "RAW HID (%@) · %04X:%04X", transport.uppercased(), vid, pid)
        case .bluetoothGC:
            return "APPLE GCCONTROLLER"
        }
    }

    var isUSB: Bool {
        if case .usbXInput = self { return true }
        return false
    }

    var isConnected: Bool {
        if case .disconnected = self { return false }
        return true
    }

    var shortTransportTag: String {
        switch self {
        case .disconnected: return "未连接"
        case .usbXInput: return "USB"
        case .rawHID(_, _, _, let t): return t.lowercased().contains("usb") ? "HID-USB" : "HID-BT"
        case .bluetoothGC: return "BLE/GC"
        }
    }
}

enum LogicalButton: String, CaseIterable, Codable, Identifiable, Hashable {
    case a, b, x, y
    case lb, rb
    case l3, r3
    case start, back, guide
    case dpadUp, dpadDown, dpadLeft, dpadRight

    var id: String { rawValue }

    var xboxName: String {
        switch self {
        case .a: return "A (South)"
        case .b: return "B (East)"
        case .x: return "X (West)"
        case .y: return "Y (North)"
        case .lb: return "LB"
        case .rb: return "RB"
        case .l3: return "L3"
        case .r3: return "R3"
        case .start: return "Menu / Start"
        case .back: return "View / Back"
        case .guide: return "Home / Guide"
        case .dpadUp: return "D-Pad ↑"
        case .dpadDown: return "D-Pad ↓"
        case .dpadLeft: return "D-Pad ←"
        case .dpadRight: return "D-Pad →"
        }
    }

    var switchName: String {
        switch self {
        case .a: return "B (下键)"
        case .b: return "A (右键)"
        case .x: return "Y (左键)"
        case .y: return "X (上键)"
        case .lb: return "L"
        case .rb: return "R"
        case .l3: return "L-Stick 按下"
        case .r3: return "R-Stick 按下"
        case .start: return "+ (加号)"
        case .back: return "− (减号)"
        case .guide: return "Home"
        case .dpadUp: return "十字键 ↑"
        case .dpadDown: return "十字键 ↓"
        case .dpadLeft: return "十字键 ←"
        case .dpadRight: return "十字键 →"
        }
    }
}

enum ButtonBehaviorMode: String, CaseIterable, Codable, Identifiable {
    case hold = "hold"
    case toggle = "toggle"
    case turbo = "turbo"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hold: return "按住 Hold"
        case .toggle: return "切换 Toggle"
        case .turbo: return "连发 Turbo"
        }
    }
}

enum StickCurveKind: String, CaseIterable, Codable, Identifiable {
    case linear = "linear"
    case precision = "precision"
    case aggressive = "aggressive"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .linear: return "线性 1.0×"
        case .precision: return "精准瞄准 1.6×"
        case .aggressive: return "敏捷响应 0.72×"
        }
    }

    var exponent: Double {
        switch self {
        case .linear: return 1.0
        case .precision: return 1.6
        case .aggressive: return 0.72
        }
    }
}

struct StickConfig: Codable, Equatable {
    var innerDeadzone: Double = 0.04   // 0.0 ... 0.25
    var outerDeadzone: Double = 0.0    // 0.0 ... 0.15
    var curve: StickCurveKind = .linear
    var invertX: Bool = false
    var invertY: Bool = false

    func apply(x: Double, y: Double) -> (Double, Double) {
        let r = hypot(x, y)
        let inner = max(0.0, min(0.4, innerDeadzone))
        let outer = max(0.0, min(0.25, outerDeadzone))
        guard r > inner else { return (0, 0) }
        let usable = max(0.05, 1.0 - inner - outer)
        let normR = min(1.0, (r - inner) / usable)
        let curvedR = pow(normR, curve.exponent)
        let scale = curvedR / r
        var ox = max(-1.0, min(1.0, x * scale))
        var oy = max(-1.0, min(1.0, y * scale))
        if invertX { ox = -ox }
        if invertY { oy = -oy }
        return (ox, oy)
    }
}

struct MappingProfile: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var swapFaceABXY: Bool = false
    var remaps: [LogicalButton: LogicalButton] = [:]
    var modes: [LogicalButton: ButtonBehaviorMode] = [:]
    var turboHz: Double = 15.0
    var triggerThreshold: Double = 25.0
    var leftStick: StickConfig = StickConfig()
    var rightStick: StickConfig = StickConfig()
    var showSwitchLabels: Bool = true

    func targetButton(for physical: LogicalButton) -> LogicalButton {
        if let custom = remaps[physical] { return custom }
        if swapFaceABXY {
            switch physical {
            case .a: return .b
            case .b: return .a
            case .x: return .y
            case .y: return .x
            default: break
            }
        }
        return physical
    }

    func mode(for physical: LogicalButton) -> ButtonBehaviorMode {
        modes[physical] ?? .hold
    }

    static let presets: [MappingProfile] = [
        MappingProfile(
            id: UUID(uuidString: "11111111-1111-4111-8111-111111111111")!,
            name: "旷野之息 / 王国之泪 (Switch 位)",
            swapFaceABXY: false,
            remaps: [:],
            modes: [:],
            turboHz: 15,
            triggerThreshold: 25,
            leftStick: StickConfig(innerDeadzone: 0.04, outerDeadzone: 0, curve: .linear),
            rightStick: StickConfig(innerDeadzone: 0.04, outerDeadzone: 0, curve: .precision),
            showSwitchLabels: true
        ),
        MappingProfile(
            id: UUID(uuidString: "22222222-2222-4222-8222-222222222222")!,
            name: "通用 Xbox / DSU (按标签互换)",
            swapFaceABXY: true,
            remaps: [:],
            modes: [:],
            turboHz: 15,
            triggerThreshold: 20,
            leftStick: StickConfig(innerDeadzone: 0.05, outerDeadzone: 0, curve: .linear),
            rightStick: StickConfig(innerDeadzone: 0.05, outerDeadzone: 0, curve: .linear),
            showSwitchLabels: false
        ),
        MappingProfile(
            id: UUID(uuidString: "33333333-3333-4333-8333-333333333333")!,
            name: "塞尔达省力跑图 (L3 切换冲刺 + 连发 A)",
            swapFaceABXY: false,
            remaps: [.l3: .a],
            modes: [.l3: .toggle, .b: .turbo],
            turboHz: 14,
            triggerThreshold: 25,
            leftStick: StickConfig(innerDeadzone: 0.04, outerDeadzone: 0, curve: .linear),
            rightStick: StickConfig(innerDeadzone: 0.04, outerDeadzone: 0, curve: .precision),
            showSwitchLabels: true
        )
    ]
}

struct PadButtons: Equatable {
    var dpadUp = false
    var dpadDown = false
    var dpadLeft = false
    var dpadRight = false

    var a = false      // South (Xbox A / Switch B)
    var b = false      // East  (Xbox B / Switch A)
    var x = false      // West  (Xbox X / Switch Y)
    var y = false      // North (Xbox Y / Switch X)

    var lb = false
    var rb = false
    var l3 = false
    var r3 = false

    var start = false
    var back = false
    var guide = false

    subscript(button: LogicalButton) -> Bool {
        get {
            switch button {
            case .a: return a
            case .b: return b
            case .x: return x
            case .y: return y
            case .lb: return lb
            case .rb: return rb
            case .l3: return l3
            case .r3: return r3
            case .start: return start
            case .back: return back
            case .guide: return guide
            case .dpadUp: return dpadUp
            case .dpadDown: return dpadDown
            case .dpadLeft: return dpadLeft
            case .dpadRight: return dpadRight
            }
        }
        set {
            switch button {
            case .a: a = newValue
            case .b: b = newValue
            case .x: x = newValue
            case .y: y = newValue
            case .lb: lb = newValue
            case .rb: rb = newValue
            case .l3: l3 = newValue
            case .r3: r3 = newValue
            case .start: start = newValue
            case .back: back = newValue
            case .guide: guide = newValue
            case .dpadUp: dpadUp = newValue
            case .dpadDown: dpadDown = newValue
            case .dpadLeft: dpadLeft = newValue
            case .dpadRight: dpadRight = newValue
            }
        }
    }

    var activeNames: [String] {
        var names: [String] = []
        if a { names.append("A/South") }
        if b { names.append("B/East") }
        if x { names.append("X/West") }
        if y { names.append("Y/North") }
        if lb { names.append("LB") }
        if rb { names.append("RB") }
        if l3 { names.append("L3") }
        if r3 { names.append("R3") }
        if start { names.append("Menu/+") }
        if back { names.append("View/-") }
        if guide { names.append("Home") }
        if dpadUp { names.append("↑") }
        if dpadDown { names.append("↓") }
        if dpadLeft { names.append("←") }
        if dpadRight { names.append("→") }
        return names
    }

    static func fromXInput(mask: UInt16) -> PadButtons {
        var b = PadButtons()
        b.dpadUp    = (mask & 0x0001) != 0
        b.dpadDown  = (mask & 0x0002) != 0
        b.dpadLeft  = (mask & 0x0004) != 0
        b.dpadRight = (mask & 0x0008) != 0
        b.start     = (mask & 0x0010) != 0
        b.back      = (mask & 0x0020) != 0
        b.l3        = (mask & 0x0040) != 0
        b.r3        = (mask & 0x0080) != 0
        b.lb        = (mask & 0x0100) != 0
        b.rb        = (mask & 0x0200) != 0
        b.guide     = (mask & 0x0400) != 0
        b.a         = (mask & 0x1000) != 0
        b.b         = (mask & 0x2000) != 0
        b.x         = (mask & 0x4000) != 0
        b.y         = (mask & 0x8000) != 0
        return b
    }
}

struct IMUState: Equatable {
    var hasData = false
    var accX: Float = 0
    var accY: Float = 0
    var accZ: Float = 0
    var gyroPitch: Float = 0
    var gyroYaw: Float = 0
    var gyroRoll: Float = 0
    var timestampUs: UInt64 = 0
}

struct GamepadSnapshot: Equatable {
    var connected = false
    var buttons = PadButtons()
    var lt: UInt8 = 0
    var rt: UInt8 = 0
    var lxRaw: Int16 = 0
    var lyRaw: Int16 = 0
    var rxRaw: Int16 = 0
    var ryRaw: Int16 = 0
    var imu = IMUState()
    var rawHex: String = "--"
    var rawLength: Int = 0
    var timestampNs: UInt64 = 0

    var lx: Double { Double(lxRaw) / (lxRaw >= 0 ? 32767.0 : 32768.0) }
    var ly: Double { Double(lyRaw) / (lyRaw >= 0 ? 32767.0 : 32768.0) }
    var rx: Double { Double(rxRaw) / (rxRaw >= 0 ? 32767.0 : 32768.0) }
    var ry: Double { Double(ryRaw) / (ryRaw >= 0 ? 32767.0 : 32768.0) }
    var ltNorm: Double { Double(lt) / 255.0 }
    var rtNorm: Double { Double(rt) / 255.0 }
}

struct LatencyStats: Equatable {
    var recentIntervalsMs: [Double] = []
    var currentHz: Double = 0
    var avgMs: Double = 0
    var p95Ms: Double = 0
    var maxMs: Double = 0
    var jitterMs: Double = 0
    var totalPackets: UInt64 = 0
}

struct LatencySnapshot: Identifiable, Equatable {
    let id = UUID()
    let label: String
    let transport: String
    let hz: Double
    let avgMs: Double
    let p95Ms: Double
    let maxMs: Double
    let jitterMs: Double
}

final class LatencyAccumulator {
    private let capacity = 180
    private var ring: [Double] = []
    private var lastNs: UInt64 = 0
    private var total: UInt64 = 0
    private var windowTimestamps: [UInt64] = []

    func reset() {
        ring.removeAll(keepingCapacity: true)
        windowTimestamps.removeAll(keepingCapacity: true)
        lastNs = 0
        total = 0
    }

    func record(timestampNs: UInt64) {
        total &+= 1
        windowTimestamps.append(timestampNs)
        let cutoff = timestampNs > 1_000_000_000 ? timestampNs - 1_000_000_000 : 0
        while let first = windowTimestamps.first, first < cutoff {
            windowTimestamps.removeFirst()
        }

        if lastNs > 0 && timestampNs > lastNs {
            let deltaMs = Double(timestampNs - lastNs) / 1_000_000.0
            if deltaMs <= 200.0 {
                ring.append(deltaMs)
                if ring.count > capacity {
                    ring.removeFirst(ring.count - capacity)
                }
            }
        }
        lastNs = timestampNs
    }

    func snapshot(nowNs: UInt64) -> LatencyStats {
        let cutoff = nowNs > 1_000_000_000 ? nowNs - 1_000_000_000 : 0
        while let first = windowTimestamps.first, first < cutoff {
            windowTimestamps.removeFirst()
        }

        var stats = LatencyStats()
        stats.recentIntervalsMs = ring
        stats.totalPackets = total
        stats.currentHz = Double(windowTimestamps.count)

        if !ring.isEmpty {
            let sum = ring.reduce(0, +)
            let avg = sum / Double(ring.count)
            let sorted = ring.sorted()
            let p95Index = min(sorted.count - 1, Int(Double(sorted.count) * 0.95))
            let variance = ring.reduce(0.0) { $0 + pow($1 - avg, 2) } / Double(ring.count)
            stats.avgMs = avg
            stats.p95Ms = sorted[p95Index]
            stats.maxMs = sorted.last ?? 0
            stats.jitterMs = sqrt(variance)
        }
        return stats
    }
}

struct StickPoint: Equatable {
    var x: Double
    var y: Double
}

struct StickTelemetry: Equatable {
    static let sectorCount = 72
    var sectorMaxRadius: [Double] = Array(repeating: 0, count: sectorCount)
    var trail: [StickPoint] = []
    var current = StickPoint(x: 0, y: 0)
    var circularityErrorPct: Double? = nil
    var coveragePct: Double = 0
    var maxObservedRadius: Double = 0

    mutating func reset() {
        sectorMaxRadius = Array(repeating: 0, count: Self.sectorCount)
        trail.removeAll(keepingCapacity: true)
        circularityErrorPct = nil
        coveragePct = 0
        maxObservedRadius = 0
    }

    mutating func push(x: Double, y: Double) {
        current = StickPoint(x: x, y: y)
        let r = hypot(x, y)
        if r > maxObservedRadius { maxObservedRadius = r }

        if let last = trail.last {
            if hypot(x - last.x, y - last.y) > 0.015 {
                trail.append(current)
                if trail.count > 90 { trail.removeFirst(trail.count - 90) }
            }
        } else {
            trail.append(current)
        }

        if r > 0.72 {
            var angle = atan2(y, x)
            if angle < 0 { angle += 2.0 * .pi }
            let idx = min(Self.sectorCount - 1, Int(angle / (2.0 * .pi) * Double(Self.sectorCount)))
            if r > sectorMaxRadius[idx] {
                sectorMaxRadius[idx] = r
            }
            let covered = sectorMaxRadius.filter { $0 > 0.72 }
            coveragePct = Double(covered.count) / Double(Self.sectorCount) * 100.0
            if covered.count >= 12 {
                let err = covered.reduce(0.0) { $0 + abs($1 - 1.0) } / Double(covered.count) * 100.0
                circularityErrorPct = err
            }
        }
    }
}

struct HIDDeviceSummary: Identifiable, Equatable {
    let id: String
    let name: String
    let manufacturer: String
    let vendorID: UInt16
    let productID: UInt16
    let transport: String
    let gcSupported: Bool
    let isDualSense: Bool
    let isSwitchPro: Bool
}

enum DualSenseTriggerPreset: String, CaseIterable, Identifiable {
    case off = "关闭"
    case bow = "弓弦阻力"
    case click = "扳机清脆脉冲"
    case vibration = "高频震动阻力"

    var id: String { rawValue }
}

struct EventLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timeString: String
    let message: String
}

struct GameIntegrationTarget: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let configDir: URL
    let supportsAutoWrite: Bool
    var isInstalled: Bool
    var dsuEnabled: Bool
}

enum GameIntegrationScanner {
    static func scan(port: UInt16, slot: UInt8) -> [GameIntegrationTarget] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let mngBase = home.appendingPathComponent("Library/Application Support/MacNativeGames")
        let fm = FileManager.default

        var targets: [GameIntegrationTarget] = []

        // MacNativeGames titles (auto-configurable via dsu.txt / dsu-server.txt / dsu-slot.txt)
        for (folder, title) in [("BotW", "塞尔达传说：旷野之息 (MacNativeGames)"), ("TOTK", "塞尔达传说：王国之泪 (MacNativeGames)")] {
            let dir = mngBase.appendingPathComponent(folder)
            let exists = fm.fileExists(atPath: dir.path)
            let enabled = exists && readWord(dir.appendingPathComponent("dsu.txt")) == "on"
                && (readWord(dir.appendingPathComponent("dsu-server.txt")) ?? "127.0.0.1:26760") == "127.0.0.1:\(port)"
                && Int(readWord(dir.appendingPathComponent("dsu-slot.txt")) ?? "0") == Int(slot)
            targets.append(GameIntegrationTarget(
                id: "mng-\(folder.lowercased())",
                name: title,
                subtitle: exists ? "支持一键读写 DSU 配置" : "未检测到数据目录",
                configDir: dir,
                supportsAutoWrite: true,
                isInstalled: exists,
                dsuEnabled: enabled
            ))
        }

        // Standard emulators supporting DSU 1001
        let emus: [(String, String, String, String)] = [
            ("ryujinx", "Ryujinx (Switch 模拟器)", "/Applications/Ryujinx.app", "设置 → Input → Motion → Enable CemuHook (127.0.0.1:\(port))"),
            ("dolphin", "Dolphin (Wii / NGC)", "/Applications/Dolphin.app", "Controllers → Alternate Input Sources → DSU Client"),
            ("cemu", "Cemu (Wii U)", "/Applications/Cemu.app", "Input Settings → Controller API → DSUController")
        ]
        for (id, name, appPath, hint) in emus {
            let installed = fm.fileExists(atPath: appPath)
            targets.append(GameIntegrationTarget(
                id: id,
                name: name,
                subtitle: hint,
                configDir: URL(fileURLWithPath: appPath),
                supportsAutoWrite: false,
                isInstalled: installed,
                dsuEnabled: false
            ))
        }
        return targets
    }

    static func configureMacNativeGame(dir: URL, enable: Bool, port: UInt16, slot: UInt8) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try (enable ? "on\n" : "off\n").write(to: dir.appendingPathComponent("dsu.txt"), atomically: true, encoding: .utf8)
        try "127.0.0.1:\(port)\n".write(to: dir.appendingPathComponent("dsu-server.txt"), atomically: true, encoding: .utf8)
        try "\(slot)\n".write(to: dir.appendingPathComponent("dsu-slot.txt"), atomically: true, encoding: .utf8)
    }

    private static func readWord(_ url: URL) -> String? {
        guard let str = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
