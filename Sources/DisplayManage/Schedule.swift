import AppKit
import Observation

struct SchedulePoint: Codable, Identifiable, Equatable {
    var id = UUID()
    /// Minutes since midnight.
    var minutes: Int
    var brightness: Int
    /// Optional MCCS color preset (VCP 0x14), e.g. 0x04 = 5000 K. nil keeps the previous one.
    var colorPreset: Int?

    var timeString: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }
}

struct ScheduleConfig: Codable, Equatable {
    var enabled = true
    /// How long a fade into the next point takes.
    var transitionMinutes = 30
    var points: [SchedulePoint] = [
        SchedulePoint(minutes: 7 * 60, brightness: 80),
        SchedulePoint(minutes: 17 * 60, brightness: 55),
        SchedulePoint(minutes: 20 * 60, brightness: 30),
        SchedulePoint(minutes: 22 * 60, brightness: 15),
    ]
}

/// Drives brightness from a daily schedule with smooth fades between points.
/// A manual change pauses the schedule until the next point starts.
@Observable
final class ScheduleEngine {
    var config: ScheduleConfig {
        didSet { save(); overrideUntil = nil; tick(force: true) }
    }
    private(set) var overrideUntil: Date?
    private(set) var lastApplied: Int?
    private var lastAppliedPreset: Int?

    private let store: DisplayStore
    private var timer: Timer?
    private static let defaultsKey = "scheduleConfig"

    init(store: DisplayStore) {
        self.store = store
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(ScheduleConfig.self, from: data) {
            config = saved
        } else {
            config = ScheduleConfig()
        }
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.tick() }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            // Monitors often need a moment before DDC answers after wake.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.store.rescan() }
        }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.tick(force: true) }
        }
    }

    var isPaused: Bool {
        if let until = overrideUntil, until > Date() { return true }
        return false
    }

    func userDidChangeManually() {
        guard config.enabled else { return }
        overrideUntil = nextPointDate(after: Date())
    }

    func resume() {
        overrideUntil = nil
        tick(force: true)
    }

    func tick(force: Bool = false) {
        guard config.enabled, !store.displays.isEmpty else { return }
        if let until = overrideUntil {
            if until > Date() { return }
            overrideUntil = nil
        }
        guard let target = targetBrightness(at: Date()) else { return }
        if force || target != lastApplied {
            lastApplied = target
            store.setAll(brightness: Double(target), manual: false)
        }
        if let preset = effectiveColorPreset(at: Date()), force || preset != lastAppliedPreset {
            lastAppliedPreset = preset
            for d in store.displays where d.capabilities?.supports(.colorPreset) ?? true {
                d.set(.colorPreset, preset)
            }
        }
    }

    /// Color preset of the active point, or of the latest earlier point that sets one (wrapping over midnight).
    func effectiveColorPreset(at date: Date) -> Int? {
        let points = sortedPoints
        guard let active = activePoint(at: date), let start = points.firstIndex(where: { $0.id == active.id }) else { return nil }
        for step in 0..<points.count {
            if let preset = points[(start - step + points.count) % points.count].colorPreset { return preset }
        }
        return nil
    }

    /// Color presets offered in the editor: what the first monitor reports, or common defaults.
    var colorPresetOptions: [Int] {
        let reported = store.displays.first?.capabilities?.values(.colorPreset).map(Int.init) ?? []
        return reported.isEmpty ? [0x01, 0x04, 0x05, 0x06, 0x08, 0x09] : reported
    }

    // MARK: - Schedule math

    private var sortedPoints: [SchedulePoint] { config.points.sorted { $0.minutes < $1.minutes } }

    func targetBrightness(at date: Date) -> Int? {
        let points = sortedPoints
        guard !points.isEmpty else { return nil }
        let now = minutesOfDay(date)

        // Active point = last one that started at or before now (wrapping to yesterday).
        let activeIndex = points.lastIndex { Double($0.minutes) <= now } ?? points.count - 1
        let active = points[activeIndex]
        let previous = points[(activeIndex - 1 + points.count) % points.count]

        var elapsed = now - Double(active.minutes)
        if elapsed < 0 { elapsed += 1440 }

        let fade = Double(max(config.transitionMinutes, 0))
        guard fade > 0, elapsed < fade, points.count > 1 else { return active.brightness }
        let t = elapsed / fade
        let eased = t * t * (3 - 2 * t) // smoothstep
        return Int((Double(previous.brightness) + (Double(active.brightness - previous.brightness)) * eased).rounded())
    }

    func activePoint(at date: Date = Date()) -> SchedulePoint? {
        let points = sortedPoints
        let now = minutesOfDay(date)
        return points.last { Double($0.minutes) <= now } ?? points.last
    }

    func nextPointDate(after date: Date) -> Date? {
        let points = sortedPoints
        guard !points.isEmpty else { return nil }
        let now = minutesOfDay(date)
        let next = points.first { Double($0.minutes) > now } ?? points[0]
        let cal = Calendar.current
        var day = cal.startOfDay(for: date)
        if Double(next.minutes) <= now { day = cal.date(byAdding: .day, value: 1, to: day)! }
        return cal.date(byAdding: .minute, value: next.minutes, to: day)
    }

    private func minutesOfDay(_ date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return Double(c.hour! * 60 + c.minute!) + Double(c.second!) / 60
    }

    private func save() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
