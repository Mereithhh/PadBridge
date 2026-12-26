import SwiftUI
import AppKit

struct MappingTabView: View {
    @ObservedObject var manager: GamepadBridgeManager
    @State private var selectedStickSide = 0 // 0 = Left, 1 = Right
    @State private var newProfileName = ""
    @State private var showNewSheet = false
    @State private var importFeedback = ""

    private var profile: MappingProfile { manager.activeProfile }

    var body: some View {
        HStack(spacing: 12) {
            profileSidebar
                .frame(width: 230)

            buttonRemapMatrix
                .frame(maxWidth: .infinity)

            stickCurveStudio
                .frame(width: 295)
        }
        .sheet(isPresented: $showNewSheet) {
            VStack(spacing: 14) {
                Text("新建映射方案")
                    .font(.system(size: 14, weight: .bold))
                TextField("例如：王国之泪 / 艾尔登法环", text: $newProfileName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                HStack {
                    Button("取消") { showNewSheet = false }
                    Button("创建") {
                        let name = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !name.isEmpty {
                            manager.createProfile(name: name)
                        }
                        newProfileName = ""
                        showNewSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newProfileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
        }
    }

    // MARK: - Left: Profile List

    private var profileSidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeaderLabel(icon: "square.stack.3d.up.fill", title: "映射方案", accent: PadTheme.violet)
                Spacer()
                Button {
                    newProfileName = ""
                    showNewSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("基于当前配置新建方案")
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(manager.profiles) { p in
                        let selected = p.id == manager.activeProfileID
                        Button {
                            manager.selectProfile(p.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name)
                                        .font(.system(size: 11.5, weight: selected ? .bold : .medium))
                                        .foregroundStyle(selected ? PadTheme.ink : PadTheme.inkSub)
                                        .lineLimit(1)
                                    Text(summaryTag(for: p))
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(selected ? PadTheme.cyan : PadTheme.inkMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if selected {
                                    Circle().fill(PadTheme.emerald).frame(width: 6, height: 6)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? PadTheme.violet.opacity(0.18) : Color.white.opacity(0.03))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(selected ? PadTheme.violet.opacity(0.55) : PadTheme.hairline, lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider().overlay(PadTheme.hairline)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(manager.exportActiveProfileJSON(), forType: .string)
                        importFeedback = "已复制方案 JSON"
                    } label: {
                        Label("复制 JSON", systemImage: "doc.on.doc")
                            .font(.system(size: 10.5))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        if let str = NSPasteboard.general.string(forType: .string), manager.importProfileJSON(str) {
                            importFeedback = "已从剪贴板导入"
                        } else {
                            importFeedback = "剪贴板无有效 JSON"
                        }
                    } label: {
                        Label("导入", systemImage: "square.and.arrow.down")
                            .font(.system(size: 10.5))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                HStack(spacing: 6) {
                    Button("重置默认") { manager.resetActiveProfileToDefault() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)

                    Button(role: .destructive) {
                        manager.deleteActiveProfile()
                    } label: {
                        Text("删除")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(manager.profiles.count <= 1)
                }

                if !importFeedback.isEmpty {
                    Text(importFeedback)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PadTheme.cyan)
                }
            }
        }
        .tactileCard()
    }

    private func summaryTag(for p: MappingProfile) -> String {
        var tags: [String] = []
        if p.swapFaceABXY { tags.append("ABXY互换") }
        if !p.remaps.isEmpty { tags.append("\(p.remaps.count)改键") }
        let toggles = p.modes.values.filter { $0 == .toggle }.count
        let turbos = p.modes.values.filter { $0 == .turbo }.count
        if toggles > 0 { tags.append("\(toggles)切换") }
        if turbos > 0 { tags.append("\(turbos)连发") }
        return tags.isEmpty ? "默认直通 · DZ \(Int(p.leftStick.innerDeadzone * 100))%" : tags.joined(separator: " · ")
    }

    // MARK: - Center: Button Remap & Mode Matrix

    private var buttonRemapMatrix: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SectionHeaderLabel(icon: "arrow.triangle.swap", title: "按键重映射 & 连发 / 切换", accent: PadTheme.cyan)
                Spacer()
                Toggle("Switch ↔ Xbox 互换", isOn: Binding(
                    get: { profile.swapFaceABXY },
                    set: { v in manager.updateActiveProfile { $0.swapFaceABXY = v } }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 11))

                Toggle("Switch 键位标注", isOn: Binding(
                    get: { profile.showSwitchLabels },
                    set: { v in manager.updateActiveProfile { $0.showSwitchLabels = v } }
                ))
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
            }

            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Text("Turbo 连发频率")
                        .font(.system(size: 10.5))
                        .foregroundStyle(PadTheme.inkSub)
                    Slider(value: Binding(
                        get: { profile.turboHz },
                        set: { v in manager.updateActiveProfile { $0.turboHz = v } }
                    ), in: 4...30, step: 1)
                    .frame(width: 110)
                    .controlSize(.mini)
                    Text("\(Int(profile.turboHz)) Hz")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PadTheme.coral)
                }

                HStack(spacing: 6) {
                    Text("扳机触发阈值")
                        .font(.system(size: 10.5))
                        .foregroundStyle(PadTheme.inkSub)
                    Slider(value: Binding(
                        get: { profile.triggerThreshold },
                        set: { v in manager.updateActiveProfile { $0.triggerThreshold = v } }
                    ), in: 5...160, step: 5)
                    .frame(width: 100)
                    .controlSize(.mini)
                    Text("\(Int(profile.triggerThreshold))/255")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(PadTheme.cyan)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PadTheme.recess)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            ScrollView {
                LazyVStack(spacing: 5) {
                    if manager.capabilities.hasBackPaddlesP1P2 {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.tap.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(PadTheme.cyan)
                            Text("P1 / P2 为手柄板载映射背键：按住任意目标键 + 按 P1/P2 绑定，按住 P1/P2 + ★ 清除（绑定后同样生效下方软件改键/连发）。")
                                .font(.system(size: 10.5))
                                .foregroundStyle(PadTheme.inkSub)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PadTheme.cyan.opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(PadTheme.cyan.opacity(0.25), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .padding(.bottom, 4)
                    }

                    ForEach(LogicalButton.allCases) { phys in
                        remapRow(physical: phys)
                    }
                }
            }
        }
        .tactileCard()
    }

    private func remapRow(physical: LogicalButton) -> some View {
        let isPhysPressed = manager.rawSnapshot.buttons[physical]
        let target = profile.targetButton(for: physical)
        let mode = profile.mode(for: physical)
        let isModified = target != physical || mode != .hold

        return HStack(spacing: 10) {
            Circle()
                .fill(isPhysPressed ? PadTheme.emerald : (isModified ? PadTheme.violet : PadTheme.inkMuted.opacity(0.4)))
                .frame(width: 7, height: 7)

            Text(profile.showSwitchLabels ? physical.switchName : physical.xboxName)
                .font(.system(size: 11.5, weight: isPhysPressed ? .bold : .medium, design: .monospaced))
                .foregroundStyle(isPhysPressed ? PadTheme.emerald : PadTheme.ink)
                .frame(width: 112, alignment: .leading)

            Image(systemName: "arrow.right")
                .font(.system(size: 9))
                .foregroundStyle(PadTheme.inkMuted)

            Picker("", selection: Binding(
                get: { target },
                set: { newTarget in
                    manager.updateActiveProfile { p in
                        if newTarget == physical && !p.swapFaceABXY {
                            p.remaps.removeValue(forKey: physical)
                        } else {
                            p.remaps[physical] = newTarget
                        }
                    }
                }
            )) {
                ForEach(LogicalButton.allCases) { opt in
                    Text(profile.showSwitchLabels ? opt.switchName : opt.xboxName).tag(opt)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 132)

            Picker("", selection: Binding(
                get: { mode },
                set: { newMode in
                    manager.updateActiveProfile { p in
                        if newMode == .hold { p.modes.removeValue(forKey: physical) }
                        else { p.modes[physical] = newMode }
                    }
                }
            )) {
                ForEach(ButtonBehaviorMode.allCases) { m in
                    Text(m.label).tag(m)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 112)

            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isPhysPressed ? PadTheme.emerald.opacity(0.12) : (isModified ? PadTheme.violet.opacity(0.08) : Color.white.opacity(0.02)))
        )
    }

    // MARK: - Right: Stick Curve Studio

    private var stickCurveStudio: some View {
        let cfg = selectedStickSide == 0 ? profile.leftStick : profile.rightStick
        let rawMag = selectedStickSide == 0
            ? hypot(manager.rawSnapshot.lx, manager.rawSnapshot.ly)
            : hypot(manager.rawSnapshot.rx, manager.rawSnapshot.ry)
        let (ox, oy) = cfg.apply(
            x: selectedStickSide == 0 ? manager.rawSnapshot.lx : manager.rawSnapshot.rx,
            y: selectedStickSide == 0 ? manager.rawSnapshot.ly : manager.rawSnapshot.ry
        )
        let outMag = hypot(ox, oy)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeaderLabel(icon: "chart.xyaxis.line", title: "摇杆死区与曲线", accent: PadTheme.violet)
                Spacer()
                Picker("", selection: $selectedStickSide) {
                    Text("左摇杆").tag(0)
                    Text("右摇杆").tag(1)
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 120)
            }

            // Live Input -> Output Response Curve Canvas
            Canvas { ctx, size in
                let pad: CGFloat = 18
                let w = size.width - pad * 2
                let h = size.height - pad * 2

                // Grid
                for i in 0...4 {
                    let f = CGFloat(i) / 4.0
                    var g = Path()
                    g.move(to: CGPoint(x: pad + w * f, y: pad))
                    g.addLine(to: CGPoint(x: pad + w * f, y: pad + h))
                    g.move(to: CGPoint(x: pad, y: pad + h * f))
                    g.addLine(to: CGPoint(x: pad + w, y: pad + h * f))
                    ctx.stroke(g, with: .color(.white.opacity(0.07)), lineWidth: 0.8)
                }

                // Linear reference diagonal
                var diag = Path()
                diag.move(to: CGPoint(x: pad, y: pad + h))
                diag.addLine(to: CGPoint(x: pad + w, y: pad))
                ctx.stroke(diag, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                // Deadzone shaded band
                let dzW = w * CGFloat(cfg.innerDeadzone)
                ctx.fill(Path(CGRect(x: pad, y: pad, width: dzW, height: h)), with: .color(PadTheme.violet.opacity(0.12)))

                // Curve plot
                var curve = Path()
                let steps = 80
                for s in 0...steps {
                    let xIn = Double(s) / Double(steps)
                    let (yOut, _) = cfg.apply(x: xIn, y: 0)
                    let px = pad + w * CGFloat(xIn)
                    let py = pad + h * CGFloat(1.0 - abs(yOut))
                    if s == 0 { curve.move(to: CGPoint(x: px, y: py)) }
                    else { curve.addLine(to: CGPoint(x: px, y: py)) }
                }
                ctx.stroke(curve, with: .color(PadTheme.cyan), lineWidth: 2.2)

                // Live input dot
                let cx = pad + w * CGFloat(min(1.0, rawMag))
                let cy = pad + h * CGFloat(1.0 - min(1.0, outMag))
                let dot = CGRect(x: cx - 5, y: cy - 5, width: 10, height: 10)
                ctx.fill(Path(ellipseIn: dot), with: .color(PadTheme.emerald))
                ctx.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 1.2)
            }
            .frame(height: 175)
            .background(PadTheme.recess)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("内圈死区 (防漂移)")
                            .font(.system(size: 11))
                            .foregroundStyle(PadTheme.inkSub)
                        Spacer()
                        Text(String(format: "%.0f%%", cfg.innerDeadzone * 100))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(PadTheme.violet)
                    }
                    Slider(value: Binding(
                        get: { cfg.innerDeadzone },
                        set: { v in updateStick { $0.innerDeadzone = v } }
                    ), in: 0...0.25, step: 0.01)
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("外圈上限提前满幅")
                            .font(.system(size: 11))
                            .foregroundStyle(PadTheme.inkSub)
                        Spacer()
                        Text(String(format: "%.0f%%", cfg.outerDeadzone * 100))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(PadTheme.cyan)
                    }
                    Slider(value: Binding(
                        get: { cfg.outerDeadzone },
                        set: { v in updateStick { $0.outerDeadzone = v } }
                    ), in: 0...0.15, step: 0.01)
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("响应曲线")
                        .font(.system(size: 11))
                        .foregroundStyle(PadTheme.inkSub)
                    Picker("", selection: Binding(
                        get: { cfg.curve },
                        set: { v in updateStick { $0.curve = v } }
                    )) {
                        ForEach(StickCurveKind.allCases) { k in
                            Text(k.label).tag(k)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                HStack(spacing: 14) {
                    Toggle("反转 X 轴", isOn: Binding(
                        get: { cfg.invertX },
                        set: { v in updateStick { $0.invertX = v } }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                    Toggle("反转 Y 轴", isOn: Binding(
                        get: { cfg.invertY },
                        set: { v in updateStick { $0.invertY = v } }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                }
            }

            Spacer()
        }
        .tactileCard()
    }

    private func updateStick(_ mutate: (inout StickConfig) -> Void) {
        manager.updateActiveProfile { p in
            if selectedStickSide == 0 {
                mutate(&p.leftStick)
            } else {
                mutate(&p.rightStick)
            }
        }
    }
}
