import AppKit
import ServiceManagement
import SwiftUI

/// Shared app state, wired together once at launch.
@MainActor
final class AppModel {
    static let shared = AppModel()

    let store = DisplayStore()
    let schedule: ScheduleEngine
    let hud = BrightnessHUD()
    let displaySleep = DisplaySleep()
    private(set) var keys: BrightnessKeys!

    private init() {
        schedule = ScheduleEngine(store: store)
        keys = BrightnessKeys { [weak self] up, fine in self?.handleKey(up: up, fine: fine) }

        store.onManualChange = { [weak self] in self?.schedule.userDidChangeManually() }
        store.onRescan = { [weak self] in self?.schedule.tick(force: true) }

        store.rescan()
        schedule.start()
        keys.start()

        // Re-scan when monitors are plugged in/out or the dock reconnects.
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            guard flags.contains(.addFlag) || flags.contains(.removeFlag) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { AppModel.shared.store.rescan() }
        }, nil)
    }

    private func handleKey(up: Bool, fine: Bool) {
        guard !store.displays.isEmpty else { return }
        let step = fine ? 1.5 : 6.25
        store.step(by: up ? step : -step)
        hud.show(level: store.averageBrightness)
    }
}

@main
struct DisplayManageApp: App {
    @Environment(\.openWindow) private var openWindow

    init() {
        if CommandLine.arguments.contains("--list") {
            Self.printDisplaysAndExit()
        }
        NSApplication.shared.setActivationPolicy(.accessory)
        _ = AppModel.shared
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: AppModel.shared)
        } label: {
            Image(systemName: "sun.max")
        }
        .menuBarExtraStyle(.window)

        Window("Zeitplan", id: "schedule") {
            ScheduleEditorView(engine: AppModel.shared.schedule)
        }
        .windowResizability(.contentSize)
    }

    private static func printDisplaysAndExit() -> Never {
        for d in DisplayDiscovery.discover() {
            let b = d.channel.readSync(.brightness)
            let c = d.channel.readSync(.contrast)
            print("\(d.productName) serial=\(d.alphanumericSerial) cgID=\(d.displayID.map(String.init) ?? "-") "
                  + "brightness=\(b.map { "\($0.current)/\($0.max)" } ?? "n/a") contrast=\(c.map { "\($0.current)/\($0.max)" } ?? "n/a")")
        }
        exit(0)
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("LaunchAtLogin failed: \(error)")
        }
    }
}
