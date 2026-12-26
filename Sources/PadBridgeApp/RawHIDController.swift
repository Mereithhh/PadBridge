import Foundation
import IOKit
import IOKit.hid

/// Enumerates all macOS HID gamepads, reads generic/unclaimed HID controllers,
/// and sends direct HID feature/output reports to DualSense (LED bar, adaptive triggers, rumble).
final class RawHIDController {
    var onDevicesChanged: (([HIDDeviceSummary]) -> Void)?
    var onRawSnapshot: ((GamepadSnapshot, HIDDeviceSummary) -> Void)?

    private var manager: IOHIDManager?
    private var devices: [IOHIDDevice] = []
    private var activeGenericDevice: IOHIDDevice?
    private var activeGenericSummary: HIDDeviceSummary?
    private var genericState = GamepadSnapshot()

    func start() {
        guard manager == nil else { return }
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = mgr

        let matches: [[String: Any]] = [
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_GamePad],
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Joystick],
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_MultiAxisController]
        ]
        IOHIDManagerSetDeviceMatchingMultiple(mgr, matches as CFArray)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(mgr, { context, _, _, device in
            guard let context else { return }
            let me = Unmanaged<RawHIDController>.fromOpaque(context).takeUnretainedValue()
            me.deviceMatched(device)
        }, ctx)

        IOHIDManagerRegisterDeviceRemovalCallback(mgr, { context, _, _, device in
            guard let context else { return }
            let me = Unmanaged<RawHIDController>.fromOpaque(context).takeUnretainedValue()
            me.deviceRemoved(device)
        }, ctx)

        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    func stop() {
        if let dev = activeGenericDevice {
            IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
            activeGenericDevice = nil
        }
        if let mgr = manager {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
        devices.removeAll()
    }

    /// Sends a USB DualSense (0x054C:0x0CE6 / 0x0DF2) output report for LED color, rumble, and adaptive triggers.
    @discardableResult
    func sendDualSenseOutput(
        red: UInt8,
        green: UInt8,
        blue: UInt8,
        leftRumble: UInt8,
        rightRumble: UInt8,
        triggerPreset: DualSenseTriggerPreset
    ) -> Bool {
        guard let ds = devices.first(where: { isDualSense($0) }) else { return false }
        let transport = stringProp(ds, kIOHIDTransportKey) ?? ""
        let isUSB = transport.lowercased().contains("usb")

        if isUSB {
            // Standard 48-byte DualSense USB Output Report (Report ID 0x02)
            var report = [UInt8](repeating: 0, count: 48)
            report[0] = 0x02
            report[1] = 0xFF // Enable rumble + right/left trigger effects
            report[2] = 0x04 // Enable LED color control (0x04)
            report[3] = rightRumble
            report[4] = leftRumble

            // Right trigger (bytes 11..21) and Left trigger (bytes 22..32)
            applyTriggerPreset(&report, offset: 11, preset: triggerPreset)
            applyTriggerPreset(&report, offset: 22, preset: triggerPreset)

            // RGB Lightbar (bytes 45..47)
            report[45] = red
            report[46] = green
            report[47] = blue

            let kr = IOHIDDeviceSetReport(ds, kIOHIDReportTypeOutput, CFIndex(0x02), &report, report.count)
            return kr == kIOReturnSuccess
        } else {
            // Bluetooth DualSense Output Report (Report ID 0x31, 78 bytes with CRC32)
            var report = [UInt8](repeating: 0, count: 78)
            report[0] = 0x31
            report[1] = 0x02 // Tag
            report[2] = 0xFF
            report[3] = 0x04
            report[4] = rightRumble
            report[5] = leftRumble
            applyTriggerPreset(&report, offset: 12, preset: triggerPreset)
            applyTriggerPreset(&report, offset: 23, preset: triggerPreset)
            report[46] = red
            report[47] = green
            report[48] = blue

            let crc = dualSenseBTCRC32(report[0..<74])
            report[74] = UInt8(crc & 0xFF)
            report[75] = UInt8((crc >> 8) & 0xFF)
            report[76] = UInt8((crc >> 16) & 0xFF)
            report[77] = UInt8((crc >> 24) & 0xFF)

            let kr = IOHIDDeviceSetReport(ds, kIOHIDReportTypeOutput, CFIndex(0x31), &report, report.count)
            return kr == kIOReturnSuccess
        }
    }

    private func applyTriggerPreset(_ buf: inout [UInt8], offset: Int, preset: DualSenseTriggerPreset) {
        switch preset {
        case .off:
            buf[offset] = 0x05 // Off
        case .bow:
            buf[offset] = 0x01 // Continuous resistance
            buf[offset + 1] = 0x20 // Start position
            buf[offset + 2] = 0xD0 // Force
        case .click:
            buf[offset] = 0x02 // Section resistance (weapon click)
            buf[offset + 1] = 0x30
            buf[offset + 2] = 0x65
            buf[offset + 3] = 0xFF
        case .vibration:
            buf[offset] = 0x06 // Vibration effect
            buf[offset + 1] = 0x18 // Frequency Hz
            buf[offset + 2] = 0xA0 // Amplitude
            buf[offset + 3] = 0x20 // Start pos
        }
    }

    private func dualSenseBTCRC32(_ slice: ArraySlice<UInt8>) -> UInt32 {
        // DualSense BT output report CRC32 is seeded with 0xA2 prefix byte
        var c: UInt32 = 0xFFFF_FFFF
        func feed(_ b: UInt8) {
            c ^= UInt32(b)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
        }
        feed(0xA2)
        for b in slice { feed(b) }
        return ~c
    }

    // MARK: - Device Lifecycle

    private func deviceMatched(_ device: IOHIDDevice) {
        if !devices.contains(where: { $0 === device }) {
            devices.append(device)
        }
        publishSummaries()

        // If this HID gamepad is NOT supported by Apple GameController, attach raw HID input reader
        let summary = makeSummary(device)
        if !summary.gcSupported && activeGenericDevice == nil {
            if IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess {
                activeGenericDevice = device
                activeGenericSummary = summary
                genericState = GamepadSnapshot()
                genericState.connected = true

                let ctx = Unmanaged.passUnretained(self).toOpaque()
                IOHIDDeviceRegisterInputValueCallback(device, { context, _, _, value in
                    guard let context else { return }
                    let me = Unmanaged<RawHIDController>.fromOpaque(context).takeUnretainedValue()
                    me.handleGenericValue(value)
                }, ctx)
                IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            }
        }
    }

    private func deviceRemoved(_ device: IOHIDDevice) {
        devices.removeAll { $0 === device }
        if activeGenericDevice === device {
            activeGenericDevice = nil
            activeGenericSummary = nil
            genericState = GamepadSnapshot()
        }
        publishSummaries()
    }

    private func handleGenericValue(_ value: IOHIDValue) {
        guard let summary = activeGenericSummary else { return }
        let elem = IOHIDValueGetElement(value)
        let page = IOHIDElementGetUsagePage(elem)
        let usage = IOHIDElementGetUsage(elem)
        let intVal = IOHIDValueGetIntegerValue(value)

        if page == kHIDPage_Button {
            let pressed = intVal != 0
            switch usage {
            case 1: genericState.buttons.a = pressed
            case 2: genericState.buttons.b = pressed
            case 3: genericState.buttons.x = pressed
            case 4: genericState.buttons.y = pressed
            case 5: genericState.buttons.lb = pressed
            case 6: genericState.buttons.rb = pressed
            case 7: genericState.lt = pressed ? 255 : 0
            case 8: genericState.rt = pressed ? 255 : 0
            case 9: genericState.buttons.back = pressed
            case 10: genericState.buttons.start = pressed
            case 11: genericState.buttons.l3 = pressed
            case 12: genericState.buttons.r3 = pressed
            case 13: genericState.buttons.guide = pressed
            default: break
            }
        } else if page == kHIDPage_GenericDesktop {
            let minV = IOHIDElementGetLogicalMin(elem)
            let maxV = IOHIDElementGetLogicalMax(elem)
            let span = max(1, maxV - minV)
            let norm = (Double(intVal - minV) / Double(span)) * 2.0 - 1.0
            let raw16 = Int16(clamping: Int(round(norm * 32767.0)))
            let inv16 = Int16(clamping: Int(round(-norm * 32767.0)))

            switch Int(usage) {
            case kHIDUsage_GD_X: genericState.lxRaw = raw16
            case kHIDUsage_GD_Y: genericState.lyRaw = inv16
            case kHIDUsage_GD_Z: genericState.rxRaw = raw16
            case kHIDUsage_GD_Rz: genericState.ryRaw = inv16
            case kHIDUsage_GD_Hatswitch:
                let hat = intVal - minV
                genericState.buttons.dpadUp    = (hat == 0 || hat == 1 || hat == 7)
                genericState.buttons.dpadRight = (hat == 1 || hat == 2 || hat == 3)
                genericState.buttons.dpadDown  = (hat == 3 || hat == 4 || hat == 5)
                genericState.buttons.dpadLeft  = (hat == 5 || hat == 6 || hat == 7)
            default: break
            }
        }

        genericState.connected = true
        genericState.timestampNs = DispatchTime.now().uptimeNanoseconds
        genericState.rawHex = String(format: "IOHID %04X:%04X (%@)", summary.vendorID, summary.productID, summary.transport)
        onRawSnapshot?(genericState, summary)
    }

    private func publishSummaries() {
        let list = devices.map { makeSummary($0) }
        onDevicesChanged?(list)
    }

    private func isDualSense(_ d: IOHIDDevice) -> Bool {
        let vid = intProp(d, kIOHIDVendorIDKey)
        let pid = intProp(d, kIOHIDProductIDKey)
        return vid == 0x054C && (pid == 0x0CE6 || pid == 0x0DF2)
    }

    private func makeSummary(_ d: IOHIDDevice) -> HIDDeviceSummary {
        let vid = UInt16(clamping: intProp(d, kIOHIDVendorIDKey))
        let pid = UInt16(clamping: intProp(d, kIOHIDProductIDKey))
        let name = stringProp(d, kIOHIDProductKey) ?? String(format: "HID Gamepad %04X:%04X", vid, pid)
        let mfr = stringProp(d, kIOHIDManufacturerKey) ?? "Unknown"
        let transport = stringProp(d, kIOHIDTransportKey) ?? "HID"
        let gcSup = boolProp(d, "GameControllerSupportedHIDDevice")
        let loc = intProp(d, kIOHIDLocationIDKey)
        return HIDDeviceSummary(
            id: "\(vid)-\(pid)-\(loc)-\(name)",
            name: name,
            manufacturer: mfr,
            vendorID: vid,
            productID: pid,
            transport: transport,
            gcSupported: gcSup,
            isDualSense: vid == 0x054C && (pid == 0x0CE6 || pid == 0x0DF2),
            isSwitchPro: vid == 0x057E && (pid == 0x2009 || pid == 0x2006 || pid == 0x2007)
        )
    }

    private func intProp(_ d: IOHIDDevice, _ key: String) -> Int {
        guard let ref = IOHIDDeviceGetProperty(d, key as CFString),
              CFGetTypeID(ref) == CFNumberGetTypeID() else { return 0 }
        var val = 0
        CFNumberGetValue((ref as! CFNumber), .intType, &val)
        return val
    }

    private func stringProp(_ d: IOHIDDevice, _ key: String) -> String? {
        guard let ref = IOHIDDeviceGetProperty(d, key as CFString),
              CFGetTypeID(ref) == CFStringGetTypeID() else { return nil }
        return (ref as! String)
    }

    private func boolProp(_ d: IOHIDDevice, _ key: String) -> Bool {
        guard let ref = IOHIDDeviceGetProperty(d, key as CFString),
              CFGetTypeID(ref) == CFBooleanGetTypeID() else { return false }
        return CFBooleanGetValue((ref as! CFBoolean))
    }
}
