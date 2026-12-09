import AppKit
import IOKit.pwr_mgt
import Observation
import os

private let log = Logger(subsystem: "io.bytebased.displaymanage", category: "sleep")

/// Puts all displays to sleep while the Mac keeps running. Any mouse or keyboard input wakes them.
/// Optionally holds a power assertion so the system itself doesn't idle-sleep in the meantime.
@Observable
final class DisplaySleep {
    var keepMacAwake: Bool {
        didSet { UserDefaults.standard.set(keepMacAwake, forKey: Self.keepAwakeKey) }
    }
    private(set) var isSleeping = false

    private var assertionID: IOPMAssertionID = 0
    private var pending: DispatchWorkItem?
    private static let keepAwakeKey = "keepMacAwakeWhileDisplaysSleep"
    /// Time to let go of mouse/keyboard after clicking, otherwise the click itself wakes the displays.
    private static let delay: TimeInterval = 1.5

    init() {
        keepMacAwake = UserDefaults.standard.object(forKey: Self.keepAwakeKey) as? Bool ?? true
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.didWake() }
    }

    func sleepDisplays() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.performSleep() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay, execute: work)
    }

    private func performSleep() {
        if keepMacAwake { holdAssertion() }
        isSleeping = true

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = ["displaysleepnow"]
        do {
            try task.run()
            log.notice("displays sent to sleep (keepMacAwake=\(self.keepMacAwake, privacy: .public))")
        } catch {
            log.error("pmset displaysleepnow failed: \(error.localizedDescription, privacy: .public)")
            didWake()
        }
    }

    private func didWake() {
        guard isSleeping else { return }
        isSleeping = false
        releaseAssertion()
        log.notice("displays woke up")
    }

    private func holdAssertion() {
        guard assertionID == 0 else { return }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "DisplayManage: displays off, Mac keeps running" as CFString,
            &assertionID)
        if result != kIOReturnSuccess {
            assertionID = 0
            log.error("could not create power assertion (\(result, privacy: .public))")
        }
    }

    private func releaseAssertion() {
        guard assertionID != 0 else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
    }
}
