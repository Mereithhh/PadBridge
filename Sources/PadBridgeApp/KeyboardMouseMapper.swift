import Foundation
import AppKit
import CoreGraphics

/// Optional Gamepad -> Keyboard & Mouse virtualizer using macOS CGEvent.
/// Strictly opt-in; checks Accessibility trust without prompting unless explicitly requested.
final class KeyboardMouseMapper {
    private var enabled = false
    private var mouseSensitivity: Double = 14.0
    private var scrollSpeed: Double = 4.0

    private var leftDown = false
    private var rightDown = false
    private var keyStates: [CGKeyCode: Bool] = [:]

    private let timerQueue = DispatchQueue(label: "dev.mereith.padbridge.km", qos: .userInteractive)
    private var tickTimer: DispatchSourceTimer?
    private let lock = NSLock()
    private var latestSnapshot = GamepadSnapshot()

    static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPrompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func configure(enabled: Bool, mouseSensitivity: Double) {
        lock.lock()
        let wasEnabled = self.enabled
        self.enabled = enabled && Self.isAccessibilityTrusted()
        self.mouseSensitivity = max(3.0, min(40.0, mouseSensitivity))
        let nowEnabled = self.enabled
        lock.unlock()

        if nowEnabled && !wasEnabled {
            startTicker()
        } else if !nowEnabled && wasEnabled {
            stopTicker()
            releaseAll()
        }
    }

    func update(snapshot: GamepadSnapshot) {
        lock.lock()
        latestSnapshot = snapshot
        lock.unlock()
    }

    private func startTicker() {
        stopTicker()
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: timerQueue)
        timer.schedule(deadline: .now() + .milliseconds(8), repeating: .milliseconds(8), leeway: .nanoseconds(0))
        timer.setEventHandler { [weak self] in
            self?.tick()
        }
        tickTimer = timer
        timer.resume()
    }

    private func stopTicker() {
        tickTimer?.cancel()
        tickTimer = nil
    }

    private func releaseAll() {
        for (code, down) in keyStates where down {
            postKey(code, down: false)
        }
        keyStates.removeAll()
        if leftDown { postMouseButton(.leftMouseUp, button: .left); leftDown = false }
        if rightDown { postMouseButton(.rightMouseUp, button: .right); rightDown = false }
    }

    private func tick() {
        lock.lock()
        let isEnabled = enabled
        let snap = latestSnapshot
        let sens = mouseSensitivity
        lock.unlock()

        guard isEnabled, snap.connected else {
            releaseAll()
            return
        }

        // Right stick -> smooth mouse cursor
        let rx = snap.rx
        let ry = snap.ry
        if hypot(rx, ry) > 0.08 {
            if let loc = CGEvent(source: nil)?.location {
                let dx = rx * sens
                let dy = -ry * sens
                let nextPt = CGPoint(x: loc.x + dx, y: loc.y + dy)
                let evType: CGEventType = leftDown ? .leftMouseDragged : .mouseMoved
                if let ev = CGEvent(mouseEventSource: nil, mouseType: evType, mouseCursorPosition: nextPt, mouseButton: .left) {
                    ev.post(tap: .cghidEventTap)
                }
            }
        }

        // Triggers -> Left/Right mouse clicks
        let wantLeft = snap.rt >= 45
        if wantLeft != leftDown {
            postMouseButton(wantLeft ? .leftMouseDown : .leftMouseUp, button: .left)
            leftDown = wantLeft
        }
        let wantRight = snap.lt >= 45
        if wantRight != rightDown {
            postMouseButton(wantRight ? .rightMouseDown : .rightMouseUp, button: .right)
            rightDown = wantRight
        }

        // Left stick -> WASD
        syncKey(13, down: snap.ly > 0.35)  // W
        syncKey(1,  down: snap.ly < -0.35) // S
        syncKey(0,  down: snap.lx < -0.35) // A
        syncKey(2,  down: snap.lx > 0.35)  // D

        // D-Pad -> Arrow keys
        syncKey(126, down: snap.buttons.dpadUp)
        syncKey(125, down: snap.buttons.dpadDown)
        syncKey(123, down: snap.buttons.dpadLeft)
        syncKey(124, down: snap.buttons.dpadRight)

        // Face & system buttons -> Space / Esc / Return / Tab
        syncKey(49, down: snap.buttons.a)     // Space
        syncKey(53, down: snap.buttons.b)     // Esc
        syncKey(36, down: snap.buttons.x)     // Return
        syncKey(48, down: snap.buttons.y)     // Tab
    }

    private func syncKey(_ code: CGKeyCode, down: Bool) {
        let prev = keyStates[code] ?? false
        guard prev != down else { return }
        keyStates[code] = down
        postKey(code, down: down)
    }

    private func postKey(_ code: CGKeyCode, down: Bool) {
        if let ev = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) {
            ev.post(tap: .cghidEventTap)
        }
    }

    private func postMouseButton(_ type: CGEventType, button: CGMouseButton) {
        guard let loc = CGEvent(source: nil)?.location else { return }
        if let ev = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: loc, mouseButton: button) {
            ev.post(tap: .cghidEventTap)
        }
    }
}
