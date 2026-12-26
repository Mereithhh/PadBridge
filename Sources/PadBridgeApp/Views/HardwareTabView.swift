import SwiftUI

struct HardwareTabView: View {
    @ObservedObject var manager: GamepadBridgeManager

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 12) {
                deviceListCard
                rumbleLabCard
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 12) {
                dualSenseHIDCard
                imuAndRawCard
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Device Matrix

    private var deviceListCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "cpu", title: "已探测到的 USB / HID 手柄设备", accent: PadTheme.cyan)
                Spacer()
                Text("共 \((manager.source.isUSB ? 1 : 0) + manager.hidDevices.count) 台")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(PadTheme.inkMuted)
            }

            ScrollView {
                VStack(spacing: 6) {
                    if case .usbXInput(let vid, let pid, let name, let ms) = manager.source {
                        deviceRow(
                            name: name,
                            detail: String(format: "USB XInput · %04X:%04X · 中断轮询 %dms (%dHz)", vid, pid, ms, ms > 0 ? 1000 / Int(ms) : 250),
                            badge: "直连接管",
                            color: PadTheme.cyan
                        )
                    }

                    ForEach(manager.hidDevices) { d in
                        deviceRow(
                            name: d.name,
                            detail: String(format: "%@ · %04X:%04X · %@%@", d.transport, d.vendorID, d.productID, d.gcSupported ? "Apple GC支持" : "Raw IOHID直读", d.isDualSense ? " · DualSense" : (d.isSwitchPro ? " · Switch Pro" : "")),
                            badge: d.isDualSense ? "HID增强" : (d.gcSupported ? "系统托管" : "RAW HID"),
                            color: d.isDualSense ? PadTheme.violet : (d.gcSupported ? PadTheme.emerald : PadTheme.amber)
                        )
                    }

                    if !manager.source.isUSB && manager.hidDevices.isEmpty {
                        Text("未检测到有线 XInput 或 HID 手柄，插入 Type-C 或连接蓝牙即可自动发现")
                            .font(.system(size: 11))
                            .foregroundStyle(PadTheme.inkMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    }
                }
            }
            .frame(height: 150)
        }
        .tactileCard()
    }

    private func deviceRow(name: String, detail: String, badge: String, color: Color) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PadTheme.ink)
                Text(detail)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(PadTheme.inkSub)
            }
            Spacer()
            Text(badge)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(color.opacity(0.18))
                .foregroundStyle(color)
                .clipShape(Capsule())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(PadTheme.recess)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Rumble Lab

    private var rumbleLabCard: some View {
        let canRumble = manager.source.isUSB || manager.hasDualSense
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "waveform", title: "双马达震动测试台", accent: PadTheme.coral)
                Spacer()
                Text(canRumble ? (manager.source.isUSB ? "USB XInput OUT 端点就绪" : "DualSense HID 就绪") : "需 USB XInput 或 DualSense")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(canRumble ? PadTheme.emerald : PadTheme.inkMuted)
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("左马达 (低频重震)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(PadTheme.inkSub)
                        Spacer()
                        Text("\(Int(manager.rumbleLeft))")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PadTheme.cyan)
                    }
                    Slider(value: $manager.rumbleLeft, in: 0...255, step: 5).controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("右马达 (高频细震)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(PadTheme.inkSub)
                        Spacer()
                        Text("\(Int(manager.rumbleRight))")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PadTheme.coral)
                    }
                    Slider(value: $manager.rumbleRight, in: 0...255, step: 5).controlSize(.small)
                }
            }

            HStack(spacing: 8) {
                Button("左马达") { manager.testRumble(left: UInt8(manager.rumbleLeft), right: 0) }
                    .buttonStyle(.bordered).controlSize(.small).disabled(!canRumble)
                Button("右马达") { manager.testRumble(left: 0, right: UInt8(manager.rumbleRight)) }
                    .buttonStyle(.bordered).controlSize(.small).disabled(!canRumble)
                Button("双马达脉冲") { manager.testRumble(left: UInt8(manager.rumbleLeft), right: UInt8(manager.rumbleRight), durationMs: 300) }
                    .buttonStyle(.borderedProminent).tint(PadTheme.cyan.opacity(0.85)).controlSize(.small).disabled(!canRumble)
                Button("双连心跳") {
                    manager.testRumble(left: 220, right: 90, durationMs: 120)
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(210)) {
                        manager.testRumble(left: 255, right: 160, durationMs: 180)
                    }
                }
                .buttonStyle(.bordered).controlSize(.small).disabled(!canRumble)
            }
            Spacer()
        }
        .tactileCard()
    }

    // MARK: - DualSense HID Studio

    private var dualSenseHIDCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "sparkles", title: "DualSense HID 硬件控制（灯条 & 自适应扳机）", accent: PadTheme.violet)
                Spacer()
                Text(manager.hasDualSense ? "已检测到 DualSense" : "未接入 DualSense")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(manager.hasDualSense ? PadTheme.emerald : PadTheme.inkMuted)
            }

            HStack(spacing: 8) {
                colorPreset("电光青", r: 0, g: 229, b: 255)
                colorPreset("赛博绿", r: 0, g: 230, b: 118)
                colorPreset("霓虹紫", r: 157, g: 107, b: 255)
                colorPreset("警示红", r: 255, g: 59, b: 92)
                colorPreset("熄灭", r: 0, g: 0, b: 0)
                Spacer()
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(red: manager.dsRed / 255, green: manager.dsGreen / 255, blue: manager.dsBlue / 255))
                    .frame(width: 28, height: 18)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.3), lineWidth: 1))
            }

            HStack(spacing: 10) {
                Text("自适应扳机 (L2/R2)")
                    .font(.system(size: 11))
                    .foregroundStyle(PadTheme.inkSub)
                Picker("", selection: $manager.dsTriggerPreset) {
                    ForEach(DualSenseTriggerPreset.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 140)

                Spacer()

                Button("下发 HID 报文") { manager.applyDualSenseHIDControls() }
                    .buttonStyle(.borderedProminent)
                    .tint(PadTheme.violet)
                    .controlSize(.small)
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
        .buttonStyle(.bordered)
        .controlSize(.mini)
    }

    // MARK: - 6-Axis IMU + Raw Hex + Event Log

    private var imuAndRawCard: some View {
        let imu = manager.outputSnapshot.imu
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionHeaderLabel(icon: "gyroscope", title: "6 轴体感 IMU & 原始报文监视", accent: PadTheme.cyan)
                Spacer()
                Text(imu.hasData ? "IMU 实时透传 DSU" : "当前手柄无 IMU（仅按键/摇杆）")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(imu.hasData ? PadTheme.emerald : PadTheme.inkMuted)
            }

            HStack(spacing: 8) {
                imuTile("GYRO PITCH", val: imu.hasData ? String(format: "%+.1f°/s", imu.gyroPitch) : "--")
                imuTile("GYRO YAW",   val: imu.hasData ? String(format: "%+.1f°/s", imu.gyroYaw) : "--")
                imuTile("GYRO ROLL",  val: imu.hasData ? String(format: "%+.1f°/s", imu.gyroRoll) : "--")
                imuTile("ACCEL (g)",  val: imu.hasData ? String(format: "%.2f", sqrt(imu.accX*imu.accX + imu.accY*imu.accY + imu.accZ*imu.accZ)) : "--")
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("RAW PACKET (\(manager.rawSnapshot.rawLength)B)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
                    Spacer()
                    Text("PKT #\(manager.latency.totalPackets)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(PadTheme.inkMuted)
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
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(manager.eventLog.prefix(12)) { entry in
                        HStack(spacing: 6) {
                            Text(entry.timeString)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(PadTheme.inkMuted)
                            Text(entry.message)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(PadTheme.inkSub)
                                .lineLimit(1)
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
            Text(label)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundStyle(PadTheme.inkMuted)
            Text(val)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(PadTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PadTheme.recess)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
