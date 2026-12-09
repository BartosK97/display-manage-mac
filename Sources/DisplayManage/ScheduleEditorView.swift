import SwiftUI

struct ScheduleEditorView: View {
    let engine: ScheduleEngine
    @State private var draft: ScheduleConfig

    init(engine: ScheduleEngine) {
        self.engine = engine
        _draft = State(initialValue: engine.config)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ab der jeweiligen Uhrzeit gilt die Helligkeit für alle externen Monitore. Zwischen zwei Punkten wird sanft übergeblendet. Optional wechselt auch die Farbtemperatur, z. B. abends auf 5000 K.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach($draft.points) { $point in
                HStack(spacing: 12) {
                    DatePicker("", selection: timeBinding($point.minutes), displayedComponents: .hourAndMinute)
                        .labelsHidden().frame(width: 80)
                    Image(systemName: "sun.max").foregroundStyle(.secondary)
                    Slider(value: Binding(get: { Double(point.brightness) },
                                          set: { point.brightness = Int($0.rounded()) }), in: 0...100)
                    Text("\(point.brightness) %").monospacedDigit().frame(width: 44, alignment: .trailing)
                    Picker("", selection: $point.colorPreset) {
                        Text("Farbe –").tag(Int?.none)
                        ForEach(engine.colorPresetOptions, id: \.self) { Text(VCPNames.colorPreset(UInt8($0))).tag(Int?.some($0)) }
                    }
                    .labelsHidden().frame(width: 110)
                    .help("Farbtemperatur ab diesem Zeitpunkt. „–“ behält die vorherige.")
                    Button(role: .destructive) {
                        draft.points.removeAll { $0.id == point.id }
                    } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .disabled(draft.points.count <= 1)
                }
            }

            Button {
                let last = draft.points.map(\.minutes).max() ?? 0
                draft.points.append(SchedulePoint(minutes: min(last + 60, 23 * 60 + 59), brightness: 50))
            } label: { Label("Zeitpunkt hinzufügen", systemImage: "plus") }
                .buttonStyle(.borderless)

            Divider()

            Stepper(value: $draft.transitionMinutes, in: 0...180, step: 5) {
                Text("Übergang: \(draft.transitionMinutes) min")
            }

            HStack {
                Button("Standard") { draft = ScheduleConfig(enabled: draft.enabled) }
                Spacer()
                Button("Übernehmen") {
                    draft.points.sort { $0.minutes < $1.minutes }
                    engine.config = draft
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft == engine.config)
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear { draft = engine.config }
    }

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(byAdding: .minute, value: minutes.wrappedValue,
                                         to: Calendar.current.startOfDay(for: Date()))! },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = c.hour! * 60 + c.minute!
            })
    }
}
