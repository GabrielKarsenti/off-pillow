import Foundation

/// The signed Shortcuts target sees transitions, not Apple's Screen Time counters.
/// One ongoing interval covers both apps. Phase time is never borrowed or refunded.
struct WakeUsage: Codable, Equatable {
    enum Stage: String, Codable {
        case journal, mirror
        var limit: TimeInterval { self == .journal ? 300 : 120 }
    }

    struct Status: Equatable {
        let stage: Stage
        let remaining: TimeInterval
        let running: Bool
        var seconds: Int { Int(ceil(remaining)) }
        var label: String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
        var exhausted: Bool { remaining <= 0 }
    }

    enum Signal { case opened(TrackedApp?), closed(TrackedApp?), foreground }
    private struct Session: Codable, Equatable {
        var since: Date
        var app: TrackedApp?
        var stage: Stage
    }
    private(set) var day: Int?
    private(set) var beforeJournal: TimeInterval = 0
    private(set) var afterJournal: TimeInterval = 0
    private var session: Session?
    private var lastEvent: Date?
    private(set) var sawClose = false
    private static let key = "sharedWakeUsage.v1"

    static func read(_ defaults: UserDefaults = Routine.prefs) -> Self {
        guard let data = defaults.data(forKey: key), let value = try? JSONDecoder().decode(Self.self, from: data)
        else { return Self() }
        return value
    }
    func save(_ defaults: UserDefaults = Routine.prefs) {
        if let bytes = try? JSONEncoder().encode(self) { defaults.set(bytes, forKey: Self.key) }
    }
    static func pair(_ list: [Habit], at now: Date) -> (journal: Habit, mirror: Habit)? {
        guard let journal = list.first(where: { $0.proof == .whoop && $0.active && $0.block }),
              let mirror = list.first(where: { $0.isBathroomMirror && $0.active && $0.block }),
              journal.open(now), mirror.open(now),
              journal.armed.map({ $0 <= now }) == true, mirror.armed.map({ $0 <= now }) == true else { return nil }
        return (journal, mirror)
    }
    static func next(_ list: [Habit], at time: Date) -> Habit? {
        guard let pair = pair(list, at: time) else { return nil }
        if !pair.journal.done(time) { return pair.journal }
        return pair.mirror.done(time) ? nil : pair.mirror
    }

    func status(_ list: [Habit], at time: Date) -> Status? {
        guard let task = Self.next(list, at: time) else { return nil }
        let stage: Stage = task.proof == .whoop ? .journal : .mirror
        let today = day == LocalDay.key(time)
        let used = today ? (stage == .journal ? beforeJournal : afterJournal) : 0
        let active = today && session?.stage == stage
        let elapsed = active ? max(0, time.timeIntervalSince(session!.since)) : 0
        let remaining = max(0, stage.limit - used - elapsed)
        return Status(stage: stage, remaining: remaining, running: active && remaining > 0)
    }
    func required(in list: [Habit], at time: Date) -> Habit? {
        guard let pair = Self.pair(list, at: time) else { return Routine.required(in: list, at: time) }
        if let extra = Routine.required(in: list.filter { $0.id != pair.mirror.id && $0.id != pair.journal.id }, at: time) {
            return extra
        }
        return status(list, at: time)?.exhausted == true ? Self.next(list, at: time) : nil
    }

    @discardableResult mutating func receive(_ signal: Signal, list: [Habit], at time: Date) -> Habit? {
        if case .opened(.youtube) = signal { return nil }
        if case .closed(.youtube) = signal { return nil }
        if let lastEvent, time < lastEvent, day != LocalDay.key(time),
           case .closed = signal { return nil }
        let today = LocalDay.key(time)
        if day != today {
            self = Self()
            day = today
        }
        guard lastEvent == nil || time >= lastEvent! else { return required(in: list, at: lastEvent!) }
        if case .closed(let app) = signal {
            sawClose = true
            // A delayed close from the old app must not pause a newer named session.
            if let app, let current = session?.app, app != current { return nil }
        }
        lastEvent = time
        if let active = session {
            let seconds = max(0, time.timeIntervalSince(active.since))
            if active.stage == .journal {
                beforeJournal = min(Stage.journal.limit, beforeJournal + seconds)
            } else {
                afterJournal = min(Stage.mirror.limit, afterJournal + seconds)
            }
            session = nil
        }
        guard case .opened(let app) = signal else { return nil }
        if let due = required(in: list, at: time) { return due }
        if let phase = status(list, at: time), !phase.exhausted {
            session = Session(since: time, app: app, stage: phase.stage)
        }
        return nil
    }

    @MainActor @discardableResult static func handle(_ signal: Signal, list: [Habit], at time: Date) -> Habit? {
        var meter = read()
        let due = meter.receive(signal, list: list, at: time)
        meter.save()
        return due
    }
}
