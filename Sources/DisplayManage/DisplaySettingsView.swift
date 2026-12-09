import AppKit
import SwiftUI

/// Advanced monitor controls: color, picture mode, sharpness, input, power and reset.
/// Only controls the monitor reports in its DDC capabilities are shown.
struct DisplaySettingsView: View {
    let store: DisplayStore
    @State private var selectedID: String?
    @State private var applyToAll = true

    private var selected: ManagedDisplay? {
        store.displays.first { $0.id == selectedID } ?? store.displays.first
    }

    private var targets: [ManagedDisplay] {
        guard let selected else { return [] }
        return applyToAll ? store.displays : [selected]
    }

    var body: some View {
        Group {
            if let display = selected {
                content(display)
            } else {
                Text("Kein DDC-fähiger Monitor gefunden.")
                    .foregroundStyle(.secondary)
                    .padding(40)
            }
        }
        .frame(width: 460)
        .onAppear { store.displays.forEach { $0.loadAdvanced() } }
    }

    @ViewBuilder
    private func content(_ display: ManagedDisplay) -> some View {
        Form {
            Section {
                if store.displays.count > 1 {
                    Picker("Monitor", selection: Binding(get: { display.id }, set: { selectedID = $0 })) {
                        ForEach(store.displays) { Text($0.name).tag($0.id) }
                    }
                    Toggle("Auf alle Monitore anwenden", isOn: $applyToAll)
                }
                if display.isLoadingAdvanced && display.values.isEmpty {
                    HStack { ProgressView().controlSize(.small); Text("Lese Monitor-Einstellungen …") }
                }
            }

            colorSection(display)
            pictureSection(display)
            inputSection(display)
            powerSection(display)
            resetSection(display)
        }
        .formStyle(.grouped)
    }

    // MARK: - Sections

    @ViewBuilder
    private func colorSection(_ d: ManagedDisplay) -> some View {
        if d.supports(.colorPreset) || d.supports(.redGain) {
            Section("Farbe") {
                if d.supports(.colorPreset) {
                    Picker("Farbtemperatur / Modus", selection: intBinding(d, .colorPreset)) {
                        ForEach(options(d, .colorPreset), id: \.self) { Text(VCPNames.colorPreset($0)).tag(Int($0)) }
                    }
                }
                ForEach([(VCP.redGain, "Rot"), (.greenGain, "Grün"), (.blueGain, "Blau")], id: \.0) { code, label in
                    if d.supports(code) { gainSlider(d, code, LocalizedStringKey(label)) }
                }
                if d.supports(.redGain) {
                    Text("Rot/Grün/Blau wirken meist nur im Modus „Benutzer“.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func pictureSection(_ d: ManagedDisplay) -> some View {
        if d.supports(.displayMode) || d.supports(.sharpness) {
            Section("Bild") {
                if d.supports(.displayMode) {
                    Picker("Bildmodus", selection: intBinding(d, .displayMode)) {
                        ForEach(options(d, .displayMode), id: \.self) { Text(VCPNames.displayMode($0)).tag(Int($0)) }
                    }
                }
                if d.supports(.sharpness) {
                    let maxValue = Double(d.values[.sharpness]?.max ?? 100)
                    LabeledContent("Schärfe") {
                        Slider(value: Binding(
                            get: { Double(d.values[.sharpness]?.current ?? 0) },
                            set: { v in targets.forEach { $0.set(.sharpness, Int(v.rounded())) } }),
                               in: 0...max(maxValue, 1), step: 1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func inputSection(_ d: ManagedDisplay) -> some View {
        if d.supports(.inputSource) {
            Section {
                HStack {
                    ForEach(options(d, .inputSource), id: \.self) { input in
                        let isCurrent = (d.values[.inputSource]?.current ?? -1) & 0xFF == Int(input)
                        Button {
                            switchInput(d, to: input)
                        } label: {
                            Label(VCPNames.input(input), systemImage: isCurrent ? "checkmark.circle.fill" : "circle")
                        }
                        // Not disabled: some monitors (e.g. Dell) report the input value unreliably.
                    }
                }
            } header: {
                Text("Eingang")
            } footer: {
Text("Beim Wechsel zeigt der Monitor das Bild eines anderen Geräts. Zurück geht es am Monitor oder von dort aus. Der markierte Eingang ist der vom Monitor gemeldete und nicht immer korrekt.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func powerSection(_ d: ManagedDisplay) -> some View {
        if d.supports(.powerMode) {
            Section {
                HStack {
                    if d.capabilities?.values(.powerMode).contains(0x04) ?? true {
                        Button("Standby") {
                            confirmTwice(title: String(localized: "Monitor in Standby versetzen?"),
                                         info: String(localized: "Aufwecken meist nur über die Power-Taste am Monitor, nicht mit Maus oder Tastatur."),
                                         confirm: String(localized: "Standby")) {
                                targets.forEach { $0.send(.powerMode, 0x04) }
                            }
                        }
                    }
                    if d.capabilities?.values(.powerMode).contains(0x05) ?? true {
                        Button("Ausschalten", role: .destructive) {
                            confirmTwice(title: String(localized: "Monitor ausschalten?"),
                                         info: String(localized: "Einschalten nur über die Power-Taste am Monitor."),
                                         confirm: String(localized: "Ausschalten")) {
                                targets.forEach { $0.send(.powerMode, 0x05) }
                            }
                        }
                    }
                }
            } header: {
                Text("Power")
            } footer: {
                Text("Für die Nacht besser „Monitore ausschalten“ im Menü: Das weckt per Maus wieder auf.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func resetSection(_ d: ManagedDisplay) -> some View {
        let resets: [(VCP, String)] = [(.resetBrightnessContrast, String(localized: "Helligkeit & Kontrast")),
                                       (.resetColor, String(localized: "Farbe")),
                                       (.factoryReset, String(localized: "Werkseinstellungen"))]
        if resets.contains(where: { d.supports($0.0) }) {
            Section("Zurücksetzen") {
                HStack {
                    ForEach(resets.filter { d.supports($0.0) }, id: \.0) { code, label in
                        Button(label, role: code == .factoryReset ? .destructive : nil) {
                            confirmTwice(title: String(localized: "\(label) zurücksetzen?"),
                                         info: String(localized: "Die Werte des Monitors werden auf Werkseinstellung gesetzt. Das lässt sich nicht rückgängig machen."),
                                         confirm: String(localized: "Zurücksetzen")) {
                                targets.forEach { $0.send(code, 1) }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func options(_ d: ManagedDisplay, _ code: VCP) -> [UInt8] {
        var list = d.capabilities?.values(code) ?? []
        // Make sure the current value is selectable even if the monitor doesn't list it.
        if let cur = d.values[code]?.current, !list.contains(UInt8(cur & 0xFF)) { list.append(UInt8(cur & 0xFF)) }
        return list
    }

    private func intBinding(_ d: ManagedDisplay, _ code: VCP) -> Binding<Int> {
        Binding(get: { (d.values[code]?.current ?? -1) & 0xFF },
                set: { v in targets.forEach { $0.set(code, v) } })
    }

    private func gainSlider(_ d: ManagedDisplay, _ code: VCP, _ label: LocalizedStringKey) -> some View {
        LabeledContent(label) {
            Slider(value: Binding(
                get: { Double(d.values[code]?.current ?? 50) },
                set: { v in targets.forEach { $0.set(code, Int(v.rounded())) } }),
                   in: 0...Double(max(d.values[code]?.max ?? 100, 1)), step: 1)
        }
    }

    private func switchInput(_ d: ManagedDisplay, to input: UInt8) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Eingang auf \(VCPNames.input(input)) wechseln?")
        alert.informativeText = String(localized: "Dieser Mac verliert dann das Bild auf dem Monitor.")
        alert.addButton(withTitle: String(localized: "Wechseln"))
        alert.addButton(withTitle: String(localized: "Abbrechen"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        targets.forEach { $0.set(.inputSource, Int(input)) }
    }

    /// Two separate confirmations for actions that are hard to undo from the Mac.
    private func confirmTwice(title: String, info: String, confirm: String, action: () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let first = NSAlert()
        first.messageText = title
        first.informativeText = info
        first.alertStyle = .warning
        first.addButton(withTitle: String(localized: "Weiter"))
        first.addButton(withTitle: String(localized: "Abbrechen"))
        guard first.runModal() == .alertFirstButtonReturn else { return }

        let second = NSAlert()
        second.messageText = String(localized: "Bist du sicher?")
        second.informativeText = applyToAll && store.displays.count > 1
            ? String(localized: "Das betrifft alle \(store.displays.count) Monitore.")
            : String(localized: "Das betrifft diesen Monitor.")
        second.alertStyle = .critical
        let ok = second.addButton(withTitle: confirm)
        ok.hasDestructiveAction = true
        second.addButton(withTitle: String(localized: "Abbrechen"))
        second.buttons.last?.keyEquivalent = "\r" // Cancel is the default on the final step
        ok.keyEquivalent = ""
        guard second.runModal() == .alertFirstButtonReturn else { return }
        action()
    }
}
