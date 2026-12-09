import SwiftUI

struct MenuContentView: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var showContrast = false
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var keysTrusted = BrightnessKeys.isTrusted

    private var store: DisplayStore { model.store }
    private var schedule: ScheduleEngine { model.schedule }
    private var displaySleep: DisplaySleep { model.displaySleep }

    private static let presets: [(String, Int)] = [("Hell", 100), ("Tag", 80), ("Abend", 40), ("Nacht", 15)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if store.displays.isEmpty {
                Text(store.isScanning ? LocalizedStringKey("Suche Monitore …") : LocalizedStringKey("Kein DDC-fähiger Monitor gefunden."))
                    .foregroundStyle(.secondary)
            } else {
                if store.displays.count > 1 {
                    sliderRow(title: "Alle", systemImage: "rectangle.on.rectangle",
                              value: Binding(get: { store.averageBrightness },
                                             set: { store.setAll(brightness: $0) }))
                    Divider()
                }
                ForEach(store.displays) { display in
                    displayRow(display)
                }
                presets
            }

            Divider()
            sleepSection
            Divider()
            scheduleSection
            Divider()
            settingsSection
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            keysTrusted = BrightnessKeys.isTrusted
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }

    private var header: some View {
        HStack {
            Text("Bildschirme").font(.headline)
            Spacer()
            Button {
                store.rescan()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Monitore neu suchen")
            .disabled(store.isScanning)
        }
    }

    @ViewBuilder
    private func displayRow(_ display: ManagedDisplay) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(display.name).font(.subheadline.weight(.medium))
                if !display.isReachable {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                        .help("Monitor antwortet nicht auf DDC")
                }
            }
            sliderRow(title: nil, systemImage: "sun.max",
                      value: Binding(get: { display.brightness },
                                     set: { display.setBrightness($0); store.onManualChange?() }))
            if showContrast {
                sliderRow(title: nil, systemImage: "circle.lefthalf.filled",
                          value: Binding(get: { display.contrast }, set: { display.setContrast($0) }))
            }
        }
    }

    private func sliderRow(title: LocalizedStringKey?, systemImage: String, value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).frame(width: 18).foregroundStyle(.secondary)
            if let title { Text(title).frame(width: 36, alignment: .leading) }
            Slider(value: value, in: 0...100)
            Text("\(Int(value.wrappedValue.rounded()))")
                .monospacedDigit().frame(width: 28, alignment: .trailing).foregroundStyle(.secondary)
        }
    }

    private func showAbout() {
        let credits = NSMutableAttributedString(
            string: String(localized: "Helligkeit externer Monitore per DDC/CI.") + "\n",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        credits.append(NSAttributedString(string: "bytebased.at", attributes: [
            .font: NSFont.systemFont(ofSize: 11), .link: URL(string: "https://bytebased.at")!]))
        credits.append(NSAttributedString(string: "  ·  ", attributes: [.font: NSFont.systemFont(ofSize: 11)]))
        credits.append(NSAttributedString(string: "GitHub", attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .link: URL(string: "https://github.com/BartosK97/display-manage-mac")!]))
        let para = NSMutableParagraphStyle(); para.alignment = .center
        credits.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: credits.length))

        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    private var sleepSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                // Close the popover so nothing on screen keeps the displays awake.
                NSApp.keyWindow?.close()
                displaySleep.sleepDisplays()
            } label: {
                Label("Monitore ausschalten", systemImage: "moon.zzz.fill")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .help("Monitore gehen in Standby, der Mac läuft weiter. Maus oder Taste weckt sie.")
            Toggle("Mac dabei wach halten", isOn: Binding(
                get: { displaySleep.keepMacAwake },
                set: { displaySleep.keepMacAwake = $0 }))
                .font(.caption)
            Text("Aufwecken mit Maus oder Tastatur.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var presets: some View {
        HStack(spacing: 6) {
            ForEach(Self.presets, id: \.0) { name, value in
                Button(LocalizedStringKey(name)) { store.setAll(brightness: Double(value)) }
                    .controlSize(.small)
            }
            Spacer()
            Toggle(isOn: $showContrast) { Image(systemName: "circle.lefthalf.filled") }
                .toggleStyle(.button).controlSize(.small).help("Kontrast anzeigen")
        }
    }

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Zeitplan (automatisch dimmen)", isOn: Binding(
                get: { schedule.config.enabled },
                set: { schedule.config.enabled = $0 }))
            if schedule.config.enabled {
                if schedule.isPaused, let until = schedule.overrideUntil {
                    HStack {
                        Text("Pausiert bis \(until.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Fortsetzen") { schedule.resume() }.controlSize(.small)
                    }
                } else if let p = schedule.activePoint(), let t = schedule.targetBrightness(at: Date()) {
                    Text("Aktiv seit \(p.timeString) · jetzt \(t) %")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Button("Zeitplan bearbeiten …") {
                    openWindow(id: "schedule")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Button("Monitor-Einstellungen …") {
                    openWindow(id: "monitor-settings")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .disabled(store.displays.isEmpty)
            }
            .controlSize(.small)
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if keysTrusted {
                Label("Helligkeitstasten steuern alle Monitore", systemImage: "keyboard")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                HStack {
                    Label("Helligkeitstasten brauchen Bedienungshilfen-Zugriff", systemImage: "keyboard")
                        .font(.caption)
                    Spacer()
                    Button("Erlauben") {
                        BrightnessKeys.requestPermission()
                    }.controlSize(.small)
                }
            }
            Toggle("Beim Anmelden starten", isOn: Binding(
                get: { launchAtLogin },
                set: { LaunchAtLogin.set($0); launchAtLogin = LaunchAtLogin.isEnabled }))
            HStack {
                Link(destination: URL(string: "https://bytebased.at")!) {
                    Text("by bytebased Studio").font(.caption)
                }
                .foregroundStyle(.secondary)
                .help("bytebased.at")
                Spacer()
                Button("Über") { showAbout() }.controlSize(.small)
                Button("Beenden") { NSApp.terminate(nil) }.controlSize(.small)
            }
        }
    }
}
