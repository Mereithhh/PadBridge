import Foundation
import AppKit
import GameController
import ServiceManagement
import Combine
import CUSBXInput

final class GamepadBridgeManager: ObservableObject {
    // Live Telemetry State
    @Published var source: InputSourceKind = .disconnected
    @Published var rawSnapshot = GamepadSnapshot()
    @Published var outputSnapshot = GamepadSnapshot()
    @Published var latency = LatencyStats()
    @Published var leftStick = StickTelemetry()
    @Published var rightStick = StickTelemetry()
    @Published var dsuStats = DSUServerStats()
    @Published var hidDevices: [HIDDeviceSummary] = []
    @Published var eventLog: [EventLogEntry] = []
    @Published var savedBenchmarks: [LatencySnapshot] = []
    @Published var gameTargets: [GameIntegrationTarget] = []

    // Profiles & Active Mapping
    @Published var profiles: [MappingProfile] = []
    @Published var activeProfileID: UUID

    // Bridge & App Preferences
    @Published var dsuEnabled = true
    @Published var dsuPort: UInt16 = 26760
    @Published var dsuSlot: UInt8 = 0
    @Published var kmEnabled = false
    @Published var kmSensitivity: Double = 14.0
    @Published var accessibilityTrusted = false
    @Published var launchAtLogin = false
    @Published var closeToMenuBar = true

    // DualSense & Appearance Controls
    @Published var formFactorOverride: ControllerFormFactor = .auto
    @Published var dsRed: Double = 0
    @Published var dsGreen: Double = 229
    @Published var dsBlue: Double = 255
    @Published var dsTriggerPreset: DualSenseTriggerPreset = .off
    @Published var rumbleLeft: Double = 180
    @Published var rumbleRight: Double = 180

    private var usbHandle: OpaquePointer?
    private let rawHID = RawHIDController()
    private let dsuServer = DSUServer()
    private let transformEngine = InputTransformEngine()
    private let kmMapper = KeyboardMouseMapper()

    private let stateLock = NSLock()
    private var activeProfileLockCopy: MappingProfile
    private var pendingSource: InputSourceKind = .disconnected
    private var pendingRaw = GamepadSnapshot()
    private var pendingOut = GamepadSnapshot()
    private var usbConnected = false
    private var latencyAcc = LatencyAccumulator()
    private var pendingLeftStick = StickTelemetry()
    private var pendingRightStick = StickTelemetry()
    private var lastOutButtons = PadButtons()
    private var pendingEvents: [EventLogEntry] = []
    private var dirty = true
    private var isAppActive = true

    private var uiTimer: Timer?
    private let turboQueue = DispatchQueue(label: "dev.mereith.padbridge.turbo", qos: .userInteractive)
    private var turboTickTimer: DispatchSourceTimer?
    private var gcObservers: [NSObjectProtocol] = []

    private let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()

    var activeProfile: MappingProfile {
        profiles.first(where: { $0.id == activeProfileID }) ?? profiles.first ?? MappingProfile.presets[0]
    }

    var hasDualSense: Bool {
        hidDevices.contains { $0.isDualSense }
    }

    var capabilities: HardwareCapabilities {
        var cap = HardwareCapabilities.detect(source: source, hasDualSense: hasDualSense)
        if formFactorOverride != .auto {
            cap.formFactor = formFactorOverride
        }
        return cap
    }

    init(previewMode: Bool = false) {
        let loaded = previewMode ? MappingProfile.presets : ProfileStore.load()
        self.profiles = loaded
        let savedIDStr = UserDefaults.standard.string(forKey: "activeProfileID")
        let initial = loaded.first(where: { $0.id.uuidString == savedIDStr }) ?? loaded[0]
        self.activeProfileID = initial.id
        self.activeProfileLockCopy = initial
        self.closeToMenuBar = UserDefaults.standard.object(forKey: "closeToMenuBar") as? Bool ?? true
        self.accessibilityTrusted = previewMode ? false : KeyboardMouseMapper.isAccessibilityTrusted()
        self.launchAtLogin = previewMode ? false : (SMAppService.mainApp.status == .enabled)

        if !previewMode {
            refreshGameTargets()
            startDSUIfEnabled()
            setupUSB()
            setupRawHID()
            setupGCControllerMonitor()
            setupWindowVisibilityObservers()
            updateUITimerForVisibility()
        }
    }

    deinit {
        uiTimer?.invalidate()
        turboTickTimer?.cancel()
        for obs in gcObservers { NotificationCenter.default.removeObserver(obs) }
        rawHID.stop()
        if let h = usbHandle { usb_xinput_destroy(h) }
        dsuServer.stop()
    }

    // MARK: - Profile Management

    func selectProfile(_ id: UUID) {
        guard let prof = profiles.first(where: { $0.id == id }) else { return }
        activeProfileID = prof.id
        UserDefaults.standard.set(prof.id.uuidString, forKey: "activeProfileID")
        syncActiveProfile(prof)
        appendLog("已切换方案：\(prof.name)")
    }

    func updateActiveProfile(_ mutate: (inout MappingProfile) -> Void) {
        guard let idx = profiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
        mutate(&profiles[idx])
        let updated = profiles[idx]
        ProfileStore.save(profiles)
        syncActiveProfile(updated)
    }

    func createProfile(name: String, basedOn sourceProfile: MappingProfile? = nil) {
        var copy = sourceProfile ?? activeProfile
        copy.id = UUID()
        copy.name = name
        profiles.append(copy)
        ProfileStore.save(profiles)
        selectProfile(copy.id)
    }

    func deleteActiveProfile() {
        guard profiles.count > 1, let idx = profiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
        let removed = profiles.remove(at: idx)
        ProfileStore.save(profiles)
        selectProfile(profiles[max(0, idx - 1)].id)
        appendLog("已删除方案：\(removed.name)")
    }

    func resetActiveProfileToDefault() {
        updateActiveProfile { prof in
            prof.swapFaceABXY = false
            prof.remaps.removeAll()
            prof.modes.removeAll()
            prof.turboHz = 15
            prof.triggerThreshold = 25
            prof.leftStick = StickConfig()
            prof.rightStick = StickConfig()
        }
        appendLog("已重置当前方案为默认映射")
    }

    func exportActiveProfileJSON() -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(activeProfile),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    func importProfileJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              var decoded = try? JSONDecoder().decode(MappingProfile.self, from: data) else {
            return false
        }
        decoded.id = UUID()
        profiles.append(decoded)
        ProfileStore.save(profiles)
        selectProfile(decoded.id)
        appendLog("已导入方案：\(decoded.name)")
        return true
    }

    private func syncActiveProfile(_ prof: MappingProfile) {
        stateLock.lock()
        activeProfileLockCopy = prof
        transformEngine.resetTransientStates()
        dirty = true
        let needTurbo = hasActiveTurboPressLocked(raw: pendingRaw, profile: prof)
        stateLock.unlock()
        syncTurboTimer(active: needTurbo)
        dsuServer.setOptions(triggerThreshold: UInt8(clamping: Int(prof.triggerThreshold)), slot: dsuSlot)
    }

    // MARK: - Bridge & Hardware Actions

    func toggleDSU(_ enabled: Bool) {
        dsuEnabled = enabled
        if enabled {
            startDSUIfEnabled()
        } else {
            dsuServer.stop()
            appendLog("DSU 1001 服务已暂停")
        }
        dsuStats = dsuServer.stats()
    }

    func applyDSUEndpoint(port: UInt16, slot: UInt8) {
        dsuPort = port
        dsuSlot = min(3, slot)
        if dsuEnabled {
            startDSUIfEnabled()
        }
        refreshGameTargets()
    }

    func toggleKeyboardMouse(_ enabled: Bool) {
        accessibilityTrusted = KeyboardMouseMapper.isAccessibilityTrusted()
        if enabled && !accessibilityTrusted {
            KeyboardMouseMapper.requestAccessibilityPrompt()
            kmEnabled = false
            appendLog("请在「系统设置 → 隐私与安全性 → 辅助功能」授权 PadBridge 后再开启键鼠映射")
            return
        }
        kmEnabled = enabled
        kmMapper.configure(enabled: enabled, mouseSensitivity: kmSensitivity)
        appendLog(enabled ? "已开启手柄 → 键鼠全局映射" : "已关闭键鼠全局映射")
    }

    func updateKMSensitivity(_ value: Double) {
        kmSensitivity = value
        kmMapper.configure(enabled: kmEnabled, mouseSensitivity: kmSensitivity)
    }

    func refreshAccessibilityStatus() {
        accessibilityTrusted = KeyboardMouseMapper.isAccessibilityTrusted()
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            appendLog(launchAtLogin ? "已开启开机自启" : "已关闭开机自启")
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            appendLog("开机自启设置失败：\(error.localizedDescription)")
        }
    }

    func setCloseToMenuBar(_ enabled: Bool) {
        closeToMenuBar = enabled
        UserDefaults.standard.set(enabled, forKey: "closeToMenuBar")
    }

    func resetTelemetry() {
        stateLock.lock()
        latencyAcc.reset()
        pendingLeftStick.reset()
        pendingRightStick.reset()
        pendingEvents.removeAll()
        dirty = true
        stateLock.unlock()

        latency = LatencyStats()
        leftStick = StickTelemetry()
        rightStick = StickTelemetry()
        eventLog = []
        appendLog("已清空示波器波形与摇杆轨迹")
    }

    func saveLatencyBenchmark() {
        guard latency.avgMs > 0 else { return }
        let snap = LatencySnapshot(
            label: "\(source.title) · \(source.shortTransportTag)",
            transport: source.shortTransportTag,
            hz: latency.currentHz > 0 ? latency.currentHz : (1000.0 / max(1.0, latency.avgMs)),
            avgMs: latency.avgMs,
            p95Ms: latency.p95Ms,
            maxMs: latency.maxMs,
            jitterMs: latency.jitterMs
        )
        savedBenchmarks.insert(snap, at: 0)
        if savedBenchmarks.count > 4 { savedBenchmarks.removeLast() }
        appendLog(String(format: "已记录延迟快照 [%@]: Avg %.1fms / P95 %.1fms / Max %.1fms", snap.transport, snap.avgMs, snap.p95Ms, snap.maxMs))
    }

    func testRumble(left: UInt8, right: UInt8, durationMs: Int = 240) {
        if let h = usbHandle, source.isUSB {
            let ok = usb_xinput_set_rumble(h, left, right)
            appendLog(ok ? "USB XInput 震动测试 (L:\(left) R:\(right))" : "USB 震动发送失败")
            if ok {
                DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + .milliseconds(durationMs)) { [weak self] in
                    guard let self, let handle = self.usbHandle else { return }
                    _ = usb_xinput_set_rumble(handle, 0, 0)
                }
            }
        } else if hasDualSense {
            let ok = rawHID.sendDualSenseOutput(
                red: UInt8(dsRed), green: UInt8(dsGreen), blue: UInt8(dsBlue),
                leftRumble: left, rightRumble: right, triggerPreset: dsTriggerPreset
            )
            appendLog(ok ? "DualSense HID 震动测试 (L:\(left) R:\(right))" : "DualSense HID 发送失败")
            if ok {
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(durationMs)) { [weak self] in
                    guard let self else { return }
                    self.rawHID.sendDualSenseOutput(
                        red: UInt8(self.dsRed), green: UInt8(self.dsGreen), blue: UInt8(self.dsBlue),
                        leftRumble: 0, rightRumble: 0, triggerPreset: self.dsTriggerPreset
                    )
                }
            }
        } else {
            appendLog("当前连接模式不支持直接下发马达震动")
        }
    }

    func applyDualSenseHIDControls() {
        let ok = rawHID.sendDualSenseOutput(
            red: UInt8(dsRed),
            green: UInt8(dsGreen),
            blue: UInt8(dsBlue),
            leftRumble: 0,
            rightRumble: 0,
            triggerPreset: dsTriggerPreset
        )
        appendLog(ok ? "已同步 DualSense 灯条与自适应扳机 (\(dsTriggerPreset.rawValue))" : "未找到可写入的 DualSense 设备")
    }

    func refreshGameTargets() {
        gameTargets = GameIntegrationScanner.scan(port: dsuPort, slot: dsuSlot)
    }

    func toggleGameTargetDSU(_ target: GameIntegrationTarget) {
        guard target.supportsAutoWrite else { return }
        do {
            try GameIntegrationScanner.configureMacNativeGame(
                dir: target.configDir,
                enable: !target.dsuEnabled,
                port: dsuPort,
                slot: dsuSlot
            )
            refreshGameTargets()
            appendLog("\(!target.dsuEnabled ? "已启用" : "已关闭") \(target.name) 的 DSU 1001 配置")
        } catch {
            appendLog("写入游戏配置失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Hardware Input Setup

    private func startDSUIfEnabled() {
        guard dsuEnabled else { return }
        dsuServer.setOptions(triggerThreshold: UInt8(clamping: Int(activeProfile.triggerThreshold)), slot: dsuSlot)
        let ok = dsuServer.start(port: dsuPort, slot: dsuSlot)
        dsuStats = dsuServer.stats()
        appendLog(ok ? "DSU 1001 已监听 127.0.0.1:\(dsuPort) (Slot \(dsuSlot))" : "DSU 启动失败：\(dsuStats.lastError ?? "unknown")")
    }

    private func setupUSB() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let reportCB: USBXInputReportCallback = { reportPtr, context in
            guard let reportPtr, let context else { return }
            let mgr = Unmanaged<GamepadBridgeManager>.fromOpaque(context).takeUnretainedValue()
            mgr.handleUSBReport(reportPtr.pointee)
        }
        let statusCB: USBXInputStatusCallback = { infoPtr, context in
            guard let infoPtr, let context else { return }
            let mgr = Unmanaged<GamepadBridgeManager>.fromOpaque(context).takeUnretainedValue()
            mgr.handleUSBStatus(infoPtr.pointee)
        }
        usbHandle = usb_xinput_create(reportCB, statusCB, ctx)
        if let h = usbHandle { usb_xinput_start(h) }
    }

    private func setupRawHID() {
        rawHID.onDevicesChanged = { [weak self] list in
            DispatchQueue.main.async {
                self?.hidDevices = list
            }
        }
        rawHID.onRawSnapshot = { [weak self] snap, summary in
            guard let self else { return }
            self.stateLock.lock()
            let hasUSB = self.usbConnected
            self.stateLock.unlock()
            guard !hasUSB else { return }
            self.ingestInput(
                raw: snap,
                source: .rawHID(vid: summary.vendorID, pid: summary.productID, name: summary.name, transport: summary.transport),
                isUSBTransport: summary.transport.lowercased().contains("usb")
            )
        }
        rawHID.start()
    }

    private func setupGCControllerMonitor() {
        GCController.shouldMonitorBackgroundEvents = true
        let connectObs = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let c = note.object as? GCController else { return }
            self.attachGCController(c)
        }
        let disconnectObs = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshGCSource()
        }
        let activeObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.isAppActive = true
            self?.dirty = true
            self?.updateUITimerForVisibility()
        }
        let resignObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.isAppActive = false
            self?.updateUITimerForVisibility()
        }
        gcObservers = [connectObs, disconnectObs, activeObs, resignObs]
        for c in GCController.controllers() {
            attachGCController(c)
        }
    }

    private func attachGCController(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        refreshGCSource()
        pad.valueChangedHandler = { [weak self, weak controller] gamepad, _ in
            guard let self, let controller else { return }
            self.handleGCReport(controller: controller, pad: gamepad)
        }
    }

    private func refreshGCSource() {
        stateLock.lock()
        let hasUSB = usbConnected
        stateLock.unlock()
        guard !hasUSB else { return }

        if let c = GCController.controllers().first(where: { $0.extendedGamepad != nil }) {
            let name = c.vendorName ?? "Bluetooth Gamepad"
            stateLock.lock()
            pendingSource = .bluetoothGC(name: name)
            pendingRaw.connected = true
            pendingOut.connected = true
            latencyAcc.reset()
            dirty = true
            stateLock.unlock()
            appendLog("检测到系统原生手柄：\(name)")
        } else {
            stateLock.lock()
            if !usbConnected {
                pendingSource = .disconnected
                pendingRaw = GamepadSnapshot()
                pendingOut = GamepadSnapshot()
                dirty = true
            }
            stateLock.unlock()
        }
    }

    // MARK: - High-Priority Pipeline Processing

    private func handleUSBStatus(_ info: USBXInputDeviceInfo) {
        let prodName: String = withUnsafePointer(to: info.product_name) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 128) { String(cString: $0) }
        }

        stateLock.lock()
        usbConnected = info.connected
        dirty = true
        if info.connected {
            pendingSource = .usbXInput(vid: info.vendor_id, pid: info.product_id, name: prodName, nominalIntervalMs: info.poll_interval_ms)
            pendingRaw.connected = true
            pendingOut.connected = true
            latencyAcc.reset()
            pendingLeftStick.reset()
            pendingRightStick.reset()
            transformEngine.resetTransientStates()
            let outCopy = pendingOut
            stateLock.unlock()
            dsuServer.pushSnapshot(outCopy, isUSB: true)
            appendLog(String(format: "USB XInput 已接入：%@ (%04X:%04X, %dms)", prodName, info.vendor_id, info.product_id, info.poll_interval_ms))
            DispatchQueue.main.async { [weak self] in self?.refreshUINow() }
        } else {
            pendingSource = .disconnected
            pendingRaw = GamepadSnapshot()
            pendingOut = GamepadSnapshot()
            transformEngine.resetTransientStates()
            let outCopy = pendingOut
            stateLock.unlock()
            syncTurboTimer(active: false)
            dsuServer.pushSnapshot(outCopy, isUSB: true)
            kmMapper.update(snapshot: outCopy)
            appendLog("USB 手柄已断开")
            DispatchQueue.main.async { [weak self] in
                self?.refreshGCSource()
                self?.refreshUINow()
            }
        }
    }

    private func handleUSBReport(_ rep: USBXInputReport) {
        var hexParts: [String] = []
        let count = Int(min(rep.raw_len, 20))
        withUnsafeBytes(of: rep.raw) { rawBuf in
            for i in 0..<count {
                hexParts.append(String(format: "%02X", rawBuf[i]))
            }
        }
        let hexStr = hexParts.joined(separator: " ")

        guard rep.valid_xinput else {
            stateLock.lock()
            pendingRaw.rawHex = hexStr
            pendingRaw.rawLength = Int(rep.raw_len)
            dirty = true
            stateLock.unlock()
            return
        }

        var snap = GamepadSnapshot()
        snap.connected = true
        snap.buttons = PadButtons.fromXInput(mask: rep.buttons_mask)
        snap.lt = rep.left_trigger
        snap.rt = rep.right_trigger
        snap.lxRaw = rep.lx
        snap.lyRaw = rep.ly
        snap.rxRaw = rep.rx
        snap.ryRaw = rep.ry
        snap.rawHex = hexStr
        snap.rawLength = Int(rep.raw_len)
        snap.timestampNs = rep.timestamp_ns

        ingestInput(raw: snap, source: nil, isUSBTransport: true)
    }

    private func handleGCReport(controller: GCController, pad: GCExtendedGamepad) {
        stateLock.lock()
        let hasUSB = usbConnected
        stateLock.unlock()
        guard !hasUSB else { return }

        let now = usb_xinput_now_ns()
        var b = PadButtons()
        b.a = pad.buttonA.isPressed
        b.b = pad.buttonB.isPressed
        b.x = pad.buttonX.isPressed
        b.y = pad.buttonY.isPressed
        b.lb = pad.leftShoulder.isPressed
        b.rb = pad.rightShoulder.isPressed
        b.l3 = pad.leftThumbstickButton?.isPressed ?? false
        b.r3 = pad.rightThumbstickButton?.isPressed ?? false
        b.start = pad.buttonMenu.isPressed
        b.back = pad.buttonOptions?.isPressed ?? false
        b.guide = pad.buttonHome?.isPressed ?? false
        b.dpadUp = pad.dpad.up.isPressed
        b.dpadDown = pad.dpad.down.isPressed
        b.dpadLeft = pad.dpad.left.isPressed
        b.dpadRight = pad.dpad.right.isPressed

        var snap = GamepadSnapshot()
        snap.connected = true
        snap.buttons = b
        snap.lt = UInt8(clamping: Int(round(pad.leftTrigger.value * 255)))
        snap.rt = UInt8(clamping: Int(round(pad.rightTrigger.value * 255)))
        snap.lxRaw = Int16(clamping: Int(round(pad.leftThumbstick.xAxis.value * 32767)))
        snap.lyRaw = Int16(clamping: Int(round(pad.leftThumbstick.yAxis.value * 32767)))
        snap.rxRaw = Int16(clamping: Int(round(pad.rightThumbstick.xAxis.value * 32767)))
        snap.ryRaw = Int16(clamping: Int(round(pad.rightThumbstick.yAxis.value * 32767)))
        snap.rawHex = "GCController (\(controller.productCategory))"
        snap.timestampNs = now

        if let motion = controller.motion {
            var imu = IMUState()
            imu.hasData = true
            imu.accX = Float(motion.gravity.x + motion.userAcceleration.x)
            imu.accY = Float(motion.gravity.y + motion.userAcceleration.y)
            imu.accZ = Float(motion.gravity.z + motion.userAcceleration.z)
            let deg = Float(180.0 / Double.pi)
            imu.gyroPitch = Float(motion.rotationRate.x) * deg
            imu.gyroYaw   = Float(motion.rotationRate.z) * deg
            imu.gyroRoll  = Float(-motion.rotationRate.y) * deg
            imu.timestampUs = now / 1000
            snap.imu = imu
        }

        ingestInput(raw: snap, source: .bluetoothGC(name: controller.vendorName ?? "Gamepad"), isUSBTransport: false)
    }

    private func ingestInput(raw: GamepadSnapshot, source overrideSource: InputSourceKind?, isUSBTransport: Bool) {
        let now = raw.timestampNs > 0 ? raw.timestampNs : usb_xinput_now_ns()

        stateLock.lock()
        if let overrideSource {
            pendingSource = overrideSource
        }
        let prof = activeProfileLockCopy
        let transformed = transformEngine.transform(raw: raw, profile: prof, nowNs: now)
        pendingRaw = raw
        pendingOut = transformed
        latencyAcc.record(timestampNs: now)
        pendingLeftStick.push(x: transformed.lx, y: transformed.ly)
        pendingRightStick.push(x: transformed.rx, y: transformed.ry)
        recordButtonEdgesLocked(newButtons: transformed.buttons)
        dirty = true
        let needTurbo = hasActiveTurboPressLocked(raw: raw, profile: prof)
        stateLock.unlock()

        syncTurboTimer(active: needTurbo)
        dsuServer.pushSnapshot(transformed, isUSB: isUSBTransport)
        kmMapper.update(snapshot: transformed)
    }

    private func hasActiveTurboPressLocked(raw: GamepadSnapshot, profile: MappingProfile) -> Bool {
        guard raw.connected else { return false }
        for (btn, mode) in profile.modes where mode == .turbo {
            if raw.buttons[btn] { return true }
        }
        return false
    }

    /// Event-driven turbo square-wave timer: runs ONLY while a turbo-assigned physical button is held down (0 wakeups otherwise).
    private func syncTurboTimer(active: Bool) {
        turboQueue.async { [weak self] in
            guard let self else { return }
            if active {
                guard self.turboTickTimer == nil else { return }
                let timer = DispatchSource.makeTimerSource(flags: .strict, queue: self.turboQueue)
                timer.schedule(deadline: .now() + .milliseconds(8), repeating: .milliseconds(8), leeway: .nanoseconds(0))
                timer.setEventHandler { [weak self] in
                    guard let self else { return }
                    self.stateLock.lock()
                    let prof = self.activeProfileLockCopy
                    let raw = self.pendingRaw
                    let isUSB = self.usbConnected
                    guard self.hasActiveTurboPressLocked(raw: raw, profile: prof) else {
                        self.stateLock.unlock()
                        self.turboTickTimer?.cancel()
                        self.turboTickTimer = nil
                        return
                    }
                    let transformed = self.transformEngine.transform(raw: raw, profile: prof, nowNs: usb_xinput_now_ns())
                    if transformed.buttons != self.pendingOut.buttons {
                        self.pendingOut = transformed
                        self.dirty = true
                        self.stateLock.unlock()
                        self.dsuServer.pushSnapshot(transformed, isUSB: isUSB)
                        self.kmMapper.update(snapshot: transformed)
                    } else {
                        self.stateLock.unlock()
                    }
                }
                self.turboTickTimer = timer
                timer.resume()
            } else {
                self.turboTickTimer?.cancel()
                self.turboTickTimer = nil
            }
        }
    }

    private func recordButtonEdgesLocked(newButtons: PadButtons) {
        if newButtons != lastOutButtons {
            let active = newButtons.activeNames
            if !active.isEmpty {
                let ts = timeFormatter.string(from: Date())
                pendingEvents.insert(EventLogEntry(timeString: ts, message: "输出: " + active.joined(separator: " + ")), at: 0)
                if pendingEvents.count > 30 { pendingEvents.removeLast(pendingEvents.count - 30) }
            }
            lastOutButtons = newButtons
        }
    }

    private func appendLog(_ text: String) {
        let entry = EventLogEntry(timeString: timeFormatter.string(from: Date()), message: text)
        stateLock.lock()
        pendingEvents.insert(entry, at: 0)
        if pendingEvents.count > 30 { pendingEvents.removeLast(pendingEvents.count - 30) }
        dirty = true
        stateLock.unlock()
    }

    // MARK: - Zero-Wakeup Background UI Refresh Loop

    private func setupWindowVisibilityObservers() {
        let names: [Notification.Name] = [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.willCloseNotification,
            NSWindow.didBecomeKeyNotification,
            NSApplication.didHideNotification,
            NSApplication.didUnhideNotification
        ]
        for name in names {
            let obs = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.updateUITimerForVisibility()
                }
            }
            gcObservers.append(obs)
        }
    }

    private func isMainWindowVisible() -> Bool {
        NSApp.windows.contains { win in
            win.title == "PadBridge" && win.isVisible && win.occlusionState.contains(.visible)
        }
    }

    private func updateUITimerForVisibility() {
        let visible = isMainWindowVisible()
        if visible {
            if uiTimer == nil {
                startUITimer()
            }
            refreshUINow()
        } else {
            // Window closed or fully occluded -> zero UI timer wakeups!
            uiTimer?.invalidate()
            uiTimer = nil
        }
    }

    private func refreshUINow() {
        let now = usb_xinput_now_ns()
        stateLock.lock()
        let wasDirty = dirty
        dirty = false
        let src = pendingSource
        let raw = pendingRaw
        let out = pendingOut
        let lat = latencyAcc.snapshot(nowNs: now)
        let ls = pendingLeftStick
        let rs = pendingRightStick
        let logs = pendingEvents
        stateLock.unlock()

        let dsu = dsuServer.stats()
        if !wasDirty && source == src && dsuStats == dsu && latency.currentHz == lat.currentHz {
            return
        }

        if source != src { source = src }
        if rawSnapshot != raw { rawSnapshot = raw }
        if outputSnapshot != out { outputSnapshot = out }
        if latency != lat { latency = lat }
        if leftStick != ls { leftStick = ls }
        if rightStick != rs { rightStick = rs }
        if eventLog != logs { eventLog = logs }
        if dsuStats != dsu { dsuStats = dsu }
    }

    private func startUITimer() {
        var tickCount = 0
        let t = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            tickCount &+= 1
            if !self.isMainWindowVisible() {
                self.updateUITimerForVisibility()
                return
            }
            if !self.isAppActive && (tickCount % 15 != 0) { return }
            self.refreshUINow()
        }
        RunLoop.main.add(t, forMode: .common)
        uiTimer = t
    }
}
