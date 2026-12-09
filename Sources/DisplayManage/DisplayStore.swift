import AppKit
import Observation

/// One controllable external display as shown in the UI.
@Observable
final class ManagedDisplay: Identifiable {
    let id: String
    var name: String
    var brightness: Double   // 0...100
    var contrast: Double     // 0...100
    var isReachable: Bool
    let channel: DDCChannel
    let displayID: CGDirectDisplayID?
    fileprivate(set) var position: CGFloat

    init(from d: DiscoveredDisplay, name: String) {
        id = d.alphanumericSerial.isEmpty ? "\(d.serial)" : d.alphanumericSerial
        self.name = name
        brightness = 50
        contrast = 50
        isReachable = false
        channel = d.channel
        displayID = d.displayID
        position = d.displayID.map { CGDisplayBounds($0).origin.x } ?? 0
    }

    func setBrightness(_ value: Double) {
        brightness = value.clamped(0, 100)
        channel.write(.brightness, value: UInt16(brightness.rounded()))
    }

    func setContrast(_ value: Double) {
        contrast = value.clamped(0, 100)
        channel.write(.contrast, value: UInt16(contrast.rounded()))
    }

    // MARK: - Advanced controls (color, input, mode, sharpness, power, reset)

    struct Value { var current: Int; var max: Int }

    private(set) var capabilities: MonitorCapabilities?
    private(set) var values: [VCP: Value] = [:]
    private(set) var isLoadingAdvanced = false

    private static let advancedCodes: [VCP] = [.colorPreset, .inputSource, .displayMode, .sharpness,
                                               .redGain, .greenGain, .blueGain]

    /// Reads capabilities (once) and the current advanced values from the monitor.
    func loadAdvanced() {
        guard !isLoadingAdvanced else { return }
        isLoadingAdvanced = true
        let knownCaps = capabilities
        DispatchQueue.global(qos: .userInitiated).async { [channel] in
            let caps = knownCaps ?? channel.capabilitiesSync().map(MonitorCapabilities.init(string:))
            var read: [VCP: Value] = [:]
            for code in Self.advancedCodes where caps?.supports(code) ?? true {
                if let v = channel.readSync(code) { read[code] = Value(current: v.current, max: v.max) }
            }
            DispatchQueue.main.async {
                self.capabilities = caps
                self.values.merge(read) { _, new in new }
                self.isLoadingAdvanced = false
            }
        }
    }

    func supports(_ code: VCP) -> Bool { capabilities?.supports(code) ?? (values[code] != nil) }

    func set(_ code: VCP, _ value: Int) {
        values[code, default: Value(current: value, max: 100)].current = value
        channel.write(code, value: UInt16(max(0, value)))
    }

    /// One-shot commands (power, reset). Reset values are re-read shortly after.
    func send(_ code: VCP, _ value: Int) {
        channel.write(code, value: UInt16(value))
        if [.factoryReset, .resetColor, .resetBrightnessContrast].contains(code) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.reloadAfterReset() }
        }
    }

    private func reloadAfterReset() {
        DispatchQueue.global(qos: .userInitiated).async { [channel] in
            let b = channel.readSync(.brightness), c = channel.readSync(.contrast)
            DispatchQueue.main.async {
                if let b { self.brightness = Double(b.current * 100 / max(b.max, 1)) }
                if let c { self.contrast = Double(c.current * 100 / max(c.max, 1)) }
                self.loadAdvanced()
            }
        }
    }
}

@Observable
final class DisplayStore {
    private(set) var displays: [ManagedDisplay] = []
    private(set) var isScanning = false
    private var emptyRetries = 0

    /// Average brightness across displays, used by the "Alle" slider.
    var averageBrightness: Double {
        guard !displays.isEmpty else { return 0 }
        return displays.map(\.brightness).reduce(0, +) / Double(displays.count)
    }

    /// Called after any user-initiated change (slider, key, preset).
    var onManualChange: (() -> Void)?
    /// Called after a rescan finished, e.g. to re-apply the schedule.
    var onRescan: (() -> Void)?

    func rescan() {
        guard !isScanning else { return }
        isScanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let found = DisplayDiscovery.discover()
            var values: [(Int?, Int?)] = []
            for d in found {
                let b = d.channel.readSync(.brightness)
                let c = d.channel.readSync(.contrast)
                values.append((b.map { $0.current * 100 / max($0.max, 1) }, c.map { $0.current * 100 / max($0.max, 1) }))
            }
            DispatchQueue.main.async {
                self.apply(found: found, values: values)
                self.isScanning = false
                if found.isEmpty, self.emptyRetries < 3 {
                    // Monitors may still be waking up or the dock is re-enumerating.
                    self.emptyRetries += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.rescan() }
                } else {
                    self.emptyRetries = 0
                }
                self.onRescan?()
            }
        }
    }

    private func apply(found: [DiscoveredDisplay], values: [(Int?, Int?)]) {
        var list: [ManagedDisplay] = []
        for (d, v) in zip(found, values) {
            let base = DisplayDiscovery.screenName(for: d.displayID) ?? d.productName
            let m = ManagedDisplay(from: d, name: base)
            if let b = v.0 { m.brightness = Double(b) }
            if let c = v.1 { m.contrast = Double(c) }
            m.isReachable = v.0 != nil
            list.append(m)
        }
        list.sort { $0.position < $1.position }
        // Identical models get a positional suffix so you can tell them apart.
        let names = Dictionary(grouping: list, by: \.name)
        for (_, group) in names where group.count > 1 {
            for (i, m) in group.enumerated() {
                let label = group.count == 2 ? (i == 0 ? String(localized: "links") : String(localized: "rechts")) : "\(i + 1)"
                m.name += " (\(label))"
            }
        }
        displays = list
        // Capabilities and color/input values load in the background for the settings window and schedule.
        list.forEach { $0.loadAdvanced() }
    }

    // MARK: - Actions

    func setAll(brightness: Double, manual: Bool = true) {
        displays.forEach { $0.setBrightness(brightness) }
        if manual { onManualChange?() }
    }

    func step(by delta: Double) {
        displays.forEach { $0.setBrightness($0.brightness + delta) }
        onManualChange?()
    }
}

extension Double {
    func clamped(_ lo: Double, _ hi: Double) -> Double { Swift.min(Swift.max(self, lo), hi) }
}
