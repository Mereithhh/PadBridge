import SwiftUI

struct HardwareTabView: View {
    @ObservedObject var manager: GamepadBridgeManager

    var body: some View {
        let caps = manager.capabilities
        return HStack(spacing: 12) {
            VStack(spacing: 12) {
                deviceListCard(caps: caps)
                if caps.hasBackPaddlesP1P2 {
                    p1p2HardwareGuideCard
                }
                rumbleLabCard(caps: caps)
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 12) {
                dualSenseHIDCard
                imuAndRawCard
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func deviceListCard(caps: HardwareCapabilities) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "cpu", title: "硬件探测与外观匹配", accent: PadTheme.cyan)
                Spacer()
                Picker("外观", selection: $manager.formFactorOverride) {
                    ForEach(ControllerFormFactor.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .controlSize(.small)
                .frame(width: 175)
            }

            if !caps.hardwareNote.isEmpty {
                Text(caps.hardwareNote)
                    .font(.system(size: 11))
                    .foregroundStyle(PadTheme.inkSub)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PadTheme.recess)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            VStack(spacing: 6) {
                if case .usbXInput(let vid, let pid, let name, let ms) = manager.source {
                    deviceRow(
                        name: name,
                        detail: String(format: "USB XInput · %04X:%04X · 中断轮询 %dms (%dHz)", vid, pid, ms, ms > 0 ? 1000 / Int(ms) : 250),
                        badge: "USB 直连",
                        color: PadTheme.cyan
                    )
                }

                ForEach(manager.hidDevices) { d in
                    deviceRow(
                        name: d.name,
                        detail: String(format: "%@ · %04X:%04X · %@", d.transport, d.vendorID, d.productID, d.gcSupported ? "Apple GC支持" : "Raw IOHID"),
                        badge: d.isDualSense ? "DualSense" : (d.gcSupported ? "系统托管" : "RAW HID"),
                        color: d.isDualSense ? PadTheme.violet : PadTheme.amber
                    )
                }
            }
        }
        .tactileCard()
    }

    private func deviceRow(name: String, detail: String, badge: String, color: Color) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(PadTheme.ink)
                Text(detail).font(.system(size: 10, design: .monospaced)).foregroundStyle(PadTheme.inkSub)
            }
            Spacer()
            Text(badge)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(color.opacity(0.16))
                .foregroundStyle(color)
                .clipShape(Capsule())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PadTheme.recess)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Dedicated P1 / P2 Back Paddle Guide (Hardware Truth!)

    private var p1p2HardwareGuideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionHeaderLabel(icon: "hand.tap.fill", title: "P1 / P2 背键硬件映射指南", accent: PadTheme.cyan)
                Spacer()
                Text("板载固件控制")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(PadTheme.cyan.opacity(0.15))
                    .foregroundStyle(PadTheme.cyan)
                    .clipShape(Capsule())
            }

            Text("8BitDo 猎户座拉伸版（80LA）的 P1 / P2 不会发送独立 USB 键值，而是在手柄硬件内直接映射为任意标准按键（不支持绑定 L3/R3 摇杆按下）。")
                .font(.system(size: 11))
                .foregroundStyle(PadTheme.inkSub)

            VStack(alignment: .leading, spacing: 5) {
                guideStep("1. 绑定背键", "按住目标按键（如 A / B / RB）不放，同时按一下 P1 或 P2；Profile 指示灯闪即绑定成功。")
                guideStep("2. 清除映射", "按住 P1（或 P2）不放，同时按一下 ★ 星号键清除。")
                guideStep("3. 快速互换两键", "同时按住两个键 + 按 ★ 星号键（重连自动恢复）。")
                guideStep("4. 实测当前触发", manager.outputSnapshot.buttons.activeNames.isEmpty ? "现在按一下 P1 或 P2，看这里实时显示的触发键值" : "当前触发：\(manager.outputSnapshot.buttons.activeNames.joined(separator: " + "))")
            }
            .padding(10)
            .background(PadTheme.recess)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .tactileCard(accent: PadTheme.cyan)
    }

    private func guideStep(_ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(PadTheme.cyan)
                .frame(width: 92, alignment: .leading)
            Text(desc)
                .font(.system(size: 10.5))
                .foregroundStyle(PadTheme.ink)
        }
    }

    // MARK: - Rumble Lab (Honest about hardware capability!)

    private func rumbleLabCard(caps: HardwareCapabilities) -> some View {
        let canRumble = caps.hasRumble && (manager.source.isUSB || manager.hasDualSense)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                SectionHeaderLabel(icon: "waveform", title: "双马达震动测试", accent: PadTheme.coral)
                Spacer()
                Text(canRumble ? "硬件马达就绪" : "当前设备无内置震动马达")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(canRumble ? PadTheme.emerald : PadTheme.inkMuted)
            }

            if !caps.hasRumble {
                Text("8BitDo Ultimate Mobile Gaming Controller（Xbox 手机拉伸版）为轻量化机身，出厂未配备震动马达；接入标准有线 Xbox 手柄或 DualSense 时会自动启用震动测试台。")
                    .font(.system(size: 11))
                    .foregroundStyle(PadTheme.inkMuted)
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("左马达").font(.system(size: 10.5)).foregroundStyle(PadTheme.inkSub)
                            Spacer()
                            Text("\(Int(manager.rumbleLeft))").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(PadTheme.cyan)
                        }
                        Slider(value: $manager.rumbleLeft, in: 0...255, step: 5).controlSize(.small)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("右马达").font(.system(size: 10.5)).foregroundStyle(PadTheme.inkSub)
                            Spacer()
                            Text("\(Int(manager.rumbleRight))").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(PadTheme.coral)
                        }
                        Slider(value: $manager.rumbleRight, in: 0...255, step: 5).controlSize(.small)
                    }
                }
                HStack(spacing: 8) {
                    Button("左震") { manager.testRumble(left: UInt8(manager.rumbleLeft), right: 0) }
                        .buttonStyle(TactilePillButtonStyle()).disabled(!canRumble)
                    Button("右震") { manager.testRumble(left: 0, right: UInt8(manager.rumbleRight)) }
                        .buttonStyle(TactilePillButtonStyle()).disabled(!canRumble)
                    Button("双马达脉冲") { manager.testRumble(left: UInt8(manager.rumbleLeft), right: UInt8(manager.rumbleRight), durationMs: 280) }
                        .buttonStyle(TactilePillButtonStyle(accent: PadTheme.cyan, prominent: true)).disabled(!canRumble)
                }
            }
        }
        .tactileCard()
    }

    // MARK: - DualSense HID Studio

    private var dualSenseHIDCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "sparkles", title: "DualSense HID 硬件控制", accent: PadTheme.violet)
                Spacer()
                Text(manager.hasDualSense ? "已接入 DualSense" : "未接入 DualSense")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(manager.hasDualSense ? PadTheme.emerald : PadTheme.inkMuted)
            }

            HStack(spacing: 7) {
                colorPreset("翡翠绿", r: 46, g: 229, b: 123)
                colorPreset("冰川蓝", r: 56, g: 176, b: 250)
                colorPreset("紫罗兰", r: 139, g: 125, b: 250)
                colorPreset("绯红", r: 242, g: 84, b: 107)
                colorPreset("熄灭", r: 0, g: 0, b: 0)
                Spacer()
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(red: manager.dsRed / 255, green: manager.dsGreen / 255, blue: manager.dsBlue / 255))
                    .frame(width: 26, height: 18)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.3), lineWidth: 1))
            }

            HStack(spacing: 10) {
                Text("自适应扳机").font(.system(size: 11)).foregroundStyle(PadTheme.inkSub)
                Picker("", selection: $manager.dsTriggerPreset) {
                    ForEach(DualSenseTriggerPreset.allCases) { p in Text(p.rawValue).tag(p) }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 140)
                Spacer()
                Button("下发 HID") { manager.applyDualSenseHIDControls() }
                    .buttonStyle(TactilePillButtonStyle(accent: PadTheme.violet, prominent: true))
                    .disabled(!manager.hasDualSense)
            }
        }
        .tactileCard(accent: manager.hasDualSense ? PadTheme.violet : nil)
    }

    private func colorPreset(_ name: String, r: Double, g: Double, b: Double) -> some View {
        Button(name) {
            manager.dsRed = r; manager.dsGreen = g; manager.dsBlue = b
            if manager.hasDualSense { manager.applyDualSenseHIDControls() }
        }
        .buttonStyle(TactilePillButtonStyle())
    }

    // MARK: - 6-Axis IMU + Raw Hex + Event Log

    private var imuAndRawCard: some View {
        let imu = manager.outputSnapshot.imu
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionHeaderLabel(icon: "gyroscope", title: "6 轴体感 IMU & 原始报文", accent: PadTheme.cyan)
                Spacer()
                Text(imu.hasData ? "IMU 实时透传 DSU" : "当前手柄无 IMU")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(imu.hasData ? PadTheme.emerald : PadTheme.inkMuted)
            }

            HStack(spacing: 8) {
                imuTile("PITCH", val: imu.hasData ? String(format: "%+.1f°/s", imu.gyroPitch) : "--")
                imuTile("YAW",   val: imu.hasData ? String(format: "%+.1f°/s", imu.gyroYaw) : "--")
                imuTile("ROLL",  val: imu.hasData ? String(format: "%+.1f°/s", imu.gyroRoll) : "--")
                imuTile("ACCEL", val: imu.hasData ? String(format: "%.2fg", sqrt(imu.accX*imu.accX + imu.accY*imu.accY + imu.accZ*imu.accZ)) : "--")
            }

            Text(manager.rawSnapshot.rawHex)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(PadTheme.cyan)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(PadTheme.recess)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(manager.eventLog.prefix(12)) { entry in
                        HStack(spacing: 6) {
                            Text(entry.timeString).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(PadTheme.inkMuted)
                            Text(entry.message).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(PadTheme.inkSub).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .tactileCard()
    }

    private func imuTile(_ label: String, val: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundStyle(PadTheme.inkMuted)
            Text(val).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(PadTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PadTheme.recess)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
