import AppKit
import ApplicationServices
import os

private let log = Logger(subsystem: "io.bytebased.displaymanage", category: "keys")

/// Intercepts the hardware brightness keys (F1/F2 or the sun keys) via a CGEventTap
/// and routes them to the external displays. Needs Accessibility permission.
final class BrightnessKeys {
    private var tap: CFMachPort?
    private var retryTimer: Timer?
    private let handler: (_ up: Bool, _ fine: Bool) -> Void

    private static let brightnessUp: Int = 2   // NX_KEYTYPE_BRIGHTNESS_UP
    private static let brightnessDown: Int = 3 // NX_KEYTYPE_BRIGHTNESS_DOWN
    private static let brightnessUpKeyCode: Int64 = 144
    private static let brightnessDownKeyCode: Int64 = 145
    private static let systemDefinedType = CGEventType(rawValue: 14)! // NX_SYSDEFINED

    var isActive: Bool { tap != nil }

    init(handler: @escaping (_ up: Bool, _ fine: Bool) -> Void) {
        self.handler = handler
    }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func start() {
        if !install() {
            // Retry quietly until the user grants Accessibility access.
            retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] t in
                if self?.install() == true { t.invalidate() }
            }
        }
    }

    @discardableResult
    private func install() -> Bool {
        guard tap == nil, AXIsProcessTrusted() else { return tap != nil }
        let mask = CGEventMask(1 << Self.systemDefinedType.rawValue)
            | CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.keyUp.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask,
                                           callback: { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<BrightnessKeys>.fromOpaque(refcon).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }, userInfo: refcon) else { return false }

        tap = port
        log.notice("event tap installed")
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            log.error("event tap disabled (\(type.rawValue, privacy: .public)), re-enabling")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        // Newer macOS delivers the brightness keys of Apple keyboards as plain key events
        // (keycode 144 = up, 145 = down), especially when no built-in display is active.
        if type == .keyDown || type == .keyUp {
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            guard code == Self.brightnessUpKeyCode || code == Self.brightnessDownKeyCode else {
                return Unmanaged.passUnretained(event)
            }
            if type == .keyDown {
                let fine = event.flags.contains([.maskAlternate, .maskShift])
                let up = code == Self.brightnessUpKeyCode
                log.notice("brightness key \(up ? "up" : "down", privacy: .public)\(fine ? " (fine)" : "", privacy: .public)")
                DispatchQueue.main.async { self.handler(up, fine) }
            }
            return Self.builtInDisplayActive ? Unmanaged.passUnretained(event) : nil
        }
        // Older path: NX_SYSDEFINED aux control button events.
        guard type == Self.systemDefinedType, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let keyCode = (ns.data1 & 0xFFFF0000) >> 16
        let keyDown = ((ns.data1 & 0xFF00) >> 8) == 0xA
        guard keyCode == Self.brightnessUp || keyCode == Self.brightnessDown else {
            return Unmanaged.passUnretained(event)
        }
        if keyDown {
            let fine = ns.modifierFlags.contains([.option, .shift])
            let up = keyCode == Self.brightnessUp
            DispatchQueue.main.async { self.handler(up, fine) }
        }
        // Let the built-in panel react too when it is on; otherwise swallow the key.
        return Self.builtInDisplayActive ? Unmanaged.passUnretained(event) : nil
    }

    private static var builtInDisplayActive: Bool {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return ids.contains { CGDisplayIsBuiltin($0) != 0 }
    }
}
