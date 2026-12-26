import Foundation

/// Thread-safe, deterministic input transform pipeline:
/// raw hardware snapshot -> deadzone/curve -> button remap -> toggle/turbo -> output snapshot.
final class InputTransformEngine {
    private var prevPhysical = PadButtons()
    private var toggleStates: [LogicalButton: Bool] = [:]
    private var turboStartNs: [LogicalButton: UInt64] = [:]

    func resetTransientStates() {
        prevPhysical = PadButtons()
        toggleStates.removeAll()
        turboStartNs.removeAll()
    }

    func transform(raw: GamepadSnapshot, profile: MappingProfile, nowNs: UInt64) -> GamepadSnapshot {
        guard raw.connected else {
            resetTransientStates()
            return raw
        }

        var out = raw
        var mappedButtons = PadButtons()

        let periodNs: UInt64 = UInt64(max(20_000_000.0, 1_000_000_000.0 / max(2.0, min(40.0, profile.turboHz))))
        let halfPeriodNs = periodNs / 2

        for physical in LogicalButton.allCases {
            let isDown = raw.buttons[physical]
            let wasDown = prevPhysical[physical]
            let target = profile.targetButton(for: physical)
            let mode = profile.mode(for: physical)

            switch mode {
            case .hold:
                if isDown {
                    mappedButtons[target] = true
                }

            case .toggle:
                if isDown && !wasDown {
                    toggleStates[physical] = !(toggleStates[physical] ?? false)
                }
                if toggleStates[physical] == true {
                    mappedButtons[target] = true
                }

            case .turbo:
                if isDown {
                    if !wasDown || turboStartNs[physical] == nil {
                        turboStartNs[physical] = nowNs
                    }
                    let start = turboStartNs[physical] ?? nowNs
                    let elapsed = nowNs >= start ? (nowNs - start) : 0
                    if (elapsed % periodNs) < halfPeriodNs {
                        mappedButtons[target] = true
                    }
                } else {
                    turboStartNs[physical] = nil
                }
            }
        }

        prevPhysical = raw.buttons
        out.buttons = mappedButtons

        // Apply independent stick deadzone + response curve + inversion
        let (lx, ly) = profile.leftStick.apply(x: raw.lx, y: raw.ly)
        let (rx, ry) = profile.rightStick.apply(x: raw.rx, y: raw.ry)

        out.lxRaw = doubleToInt16(lx)
        out.lyRaw = doubleToInt16(ly)
        out.rxRaw = doubleToInt16(rx)
        out.ryRaw = doubleToInt16(ry)

        return out
    }

    private func doubleToInt16(_ v: Double) -> Int16 {
        let clamped = max(-1.0, min(1.0, v))
        if clamped >= 0 {
            return Int16(clamping: Int(round(clamped * 32767.0)))
        } else {
            return Int16(clamping: Int(round(clamped * 32768.0)))
        }
    }
}
