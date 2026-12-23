import Foundation

enum Proof: String, Codable, CaseIterable {
    case photo = "Photo"
    case timer = "Timer"
    case manual = "Check-in"
    case whoop = "WHOOP"
    var symbol: String {
        switch self {
        case .photo: "camera.fill"
        case .timer: "timer"
        case .manual: "checkmark"
        case .whoop: "book.closed.fill"
        }
    }
}

enum PhotoRule: String, Codable {
    case bathroomMirror
}

struct Habit: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var symbol = "sparkle"
    var color = 0
    var hour = 6
    var minute = 0
    var days = Set(1...7)
    var proof = Proof.photo
    var evidence = ""
    var selfie = false
    var duration = 120
    var notify = true
    var active = true
    var block = true
    var completed: Date?
    var started: Date?
    var armed: Date?
    // Optional so earlier installations decode in place.
    var pausedAt: Date?
    var guided: Bool?
    var goalMinutes: Int?
    var photoRule: PhotoRule?
    var wakeDay: Bool?
    var isWakeCheck: Bool { isBathroomMirror || proof == .whoop || wakeDay == true }
    var hasGuide: Bool { proof == .photo && !isBathroomMirror && (guided ?? (symbol == "mouth.fill")) }
    var isTimer: Bool { proof == .timer || hasGuide }
    static let mirrorSymbol = "person.crop.rectangle"
    static let mirrorEvidence =
        "Show your reflection holding the phone in a bathroom mirror. Include a sink, shower or other bathroom fixture. Your face can be covered."
    static var bathroomMirror: Habit {
        Habit(title: "Bathroom mirror", symbol: mirrorSymbol, notify: false, photoRule: .bathroomMirror)
    }
    static var whoopJournal: Habit {
        Habit(title: "WHOOP Journal", symbol: Proof.whoop.symbol, color: 3, proof: .whoop, notify: false)
    }
    // WHOOP's morning prompt records the previous calendar day's behaviors.
    // Calendar arithmetic keeps the entry date stable across DST changes.
    func journalDate(_ now: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: start(now, calendar: calendar))
        return calendar.date(byAdding: .day, value: -1, to: day)!
    }
    func journalLabel(_ now: Date) -> String {
        journalDate(now).formatted(.dateTime.month(.wide).day().year())
    }
    func acceptsJournal(day: Date, started: Date, at time: Date) -> Bool {
        proof == .whoop && open(time) && !done(time) && started <= time &&
            started >= start(time) && day == journalDate(time)
    }
    static func matchesJournalRow(_ day: Date, previous: String, today: String, checked: Bool) -> Bool {
        let names = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
        let index = Calendar(identifier: .gregorian).component(.weekday, from: day) - 1
        return checked && previous.uppercased() == names[index] && today.uppercased() == names[(index + 1) % 7]
    }
    static func matchesJournal(
        _ expected: Date, isJournal: Bool, year: Int, month: Int, savedDay: Int, greenDot: Bool, saved: Bool
    ) -> Bool {
        let target = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: expected)
        return isJournal && (greenDot || saved) && target.year == year
            && target.month == month && target.day == savedDay
    }
    var isBathroomMirror: Bool {
        proof == .photo && photoRule == .bathroomMirror
    }
    var photoInstructions: String {
        if isBathroomMirror { return Self.mirrorEvidence }
        return evidence.isEmpty ? "Take a photo showing this routine." : evidence
    }
    var photoAction: String {
        isBathroomMirror ? "Take mirror photo" : selfie ? "Take a selfie" : "Take a photo"
    }
    /// Match the original single daily preset, including the saved 8 AM version.
    /// Leave separately configured routines, paused plans and custom proofs alone.
    var isLegacyMorning: Bool {
        let original = Self.brushing
        return active && block && proof == .photo && selfie && title == original.title
            && evidence == original.evidence && symbol == original.symbol
            && days == original.days && (hour == 6 || hour == 8) && minute == 0
    }
    static var brushing: Habit {
        Habit(
            title: "Brush your teeth", symbol: "mouth.fill",
            evidence: "Show your face with the head of a toothbrush at or inside your mouth.", selfie: true)
    }
    var minutes: Int { hour * 60 + minute }
    var dayLabel: String {
        if days.count == 7 { return "Every day" }
        if days == Set(2...6) { return "Weekdays" }
        if days == [1, 7] { return "Weekends" }
        return days.sorted().map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
    }
    func boundary(_ date: Date, calendar c: Calendar = .current) -> Date {
        c.date(
            bySettingHour: hour, minute: minute, second: 0, of: date,
            matchingPolicy: .nextTime, repeatedTimePolicy: .first) ?? c.startOfDay(for: date)
    }
    func start(_ now: Date, calendar c: Calendar = .current) -> Date {
        let today = boundary(now, calendar: c)
        // Morning checks belong to today's wake time, even before it arrives.
        // Other routines (e.g. evening timers) may still span midnight.
        if isWakeCheck || now >= today { return today }
        return boundary(c.date(byAdding: .day, value: -1, to: c.startOfDay(for: now))!, calendar: c)
    }
    func next(_ now: Date, calendar c: Calendar = .current) -> Date {
        for offset in 0...7 {
            let day = c.date(byAdding: .day, value: offset, to: c.startOfDay(for: now))!
            let date = boundary(day, calendar: c)
            if date > now && days.contains(c.component(.weekday, from: day)) { return date }
        }
        return .distantFuture
    }
    func due(_ now: Date, calendar c: Calendar = .current) -> Bool {
        let slot = start(now, calendar: c)
        return active && now >= slot && days.contains(c.component(.weekday, from: slot))
    }
    func done(_ now: Date, calendar c: Calendar = .current) -> Bool {
        guard let completed else { return false }
        return completed >= start(now, calendar: c) && completed <= now
    }
    func blocks(_ now: Date) -> Bool {
        block && due(now) && !done(now) && (armed ?? .distantFuture) <= now
    }
    func acceptsCapture(opened: Date?, at now: Date, calendar c: Calendar = .current) -> Bool {
        guard proof == .photo, let opened else { return false }
        return opened >= start(now, calendar: c) && opened <= now
    }
    func deadline(_ now: Date) -> Date? {
        guard pausedAt == nil, let started, started >= start(now), started <= now else { return nil }
        return started.addingTimeInterval(Double(duration))
    }
    func remaining(_ now: Date) -> TimeInterval? {
        guard isTimer, let started, started >= start(now), started <= now else { return nil }
        return max(0, Double(duration) - max(0, (pausedAt ?? now).timeIntervalSince(started)))
    }
    mutating func toggleTimer(at now: Date) {
        guard isTimer, due(now), !done(now) else { return }
        if let left = remaining(now) {
            guard left > 0 else { return }
            if let pausedAt {
                started = started?.addingTimeInterval(max(0, now.timeIntervalSince(pausedAt)))
                self.pausedAt = nil
            } else {
                pausedAt = now
            }
        } else {
            started = now
            pausedAt = nil
        }
    }
    mutating func resetTimer() {
        started = nil
        pausedAt = nil
    }
    func open(_ now: Date, calendar c: Calendar = .current) -> Bool {
        guard due(now, calendar: c) else { return false }
        // A new evening routine created in the morning shouldn't ask for yesterday.
        return (armed ?? .distantPast) <= now || start(now, calendar: c) >= c.startOfDay(for: now)
            || done(now, calendar: c) || (started ?? .distantPast) >= start(now, calendar: c)
    }
    func end(_ now: Date, calendar c: Calendar = .current) -> Date {
        let day = c.startOfDay(for: start(now, calendar: c))
        let tomorrow = c.date(byAdding: .day, value: 1, to: day)!
        return isWakeCheck ? tomorrow : boundary(tomorrow, calendar: c)
    }
    func goal(_ now: Date, calendar c: Calendar = .current) -> Date? {
        goalMinutes.map { start(now, calendar: c).addingTimeInterval(Double($0 * 60)) }
    }
    var notificationCount: Int { active && notify ? (days.count == 7 ? 1 : days.count) : 0 }
    mutating func reconcile(previous: Habit?, at now: Date) {
        if previous?.isWakeCheck == true && !isWakeCheck { wakeDay = true }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        evidence = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        if isBathroomMirror || proof == .whoop {
            goalMinutes = nil
            selfie = false
            guided = false
        }
        let rescheduled = previous?.minutes != minutes || previous?.days != days || previous?.active != active
        if rescheduled || previous?.block != block { armed = isWakeCheck ? boundary(now) : next(now) }
        if rescheduled || previous?.title != title || previous?.proof != proof
            || (proof == .timer && previous?.duration != duration) || previous?.evidence != evidence
            || previous?.photoRule != photoRule
        {
            if isWakeCheck, let previous, previous.done(now), previous.proof == proof,
                previous.photoRule == photoRule, previous.evidence == evidence,
                let finish = previous.completed, finish >= boundary(now) {
                completed = finish
            } else {
                completed = nil
            }
            resetTimer()
        } else {
            completed = previous?.completed
            started = previous?.started
            pausedAt = previous?.pausedAt
            if !isTimer || previous?.duration != duration { resetTimer() }
        }
    }
}

enum Routine {
    #if SCREEN_TIME
    static let prefs = UserDefaults(suiteName: "group.local.offpillow.brush")!
    #elseif DEBUG && targetEnvironment(simulator)
    static let prefs =
        ProcessInfo.processInfo.environment["BRUSH_TEST_SUITE"].flatMap { UUID(uuidString: $0) }
        .flatMap { UserDefaults(suiteName: $0.uuidString) } ?? UserDefaults.standard
    #else
    static let prefs = UserDefaults.standard
    #endif
    static let mirrorVersion = "bathroomMirrorInstalled"
    static let journalVersion = "whoopJournalInstalled"
    static let previousMorning = "previousMorningForHistory"

    // This also runs for a cold Shortcuts invocation before Wake has ever been opened.
    static func load(from defaults: UserDefaults = prefs, at now: Date = .now) -> [Habit] {
        let list = loadMirror(from: defaults, at: now)
        if defaults.bool(forKey: journalVersion) {
            // A Shortcuts invocation can be the first launch after an update.
            guard let bytes = defaults.data(forKey: "morningPlan"),
                let plan = try? JSONDecoder().decode(MorningPlan.self, from: bytes),
                let wake = list.first(where: { $0.id == plan.habitID && $0.active }),
                wake.isWakeCheck || plan.alarm else { return list }
            let linked = aligned(list, to: wake, at: now)
            if linked != list { try? save(linked, to: defaults) }
            return linked
        }
        // Only upgrade this phone's untouched preset. Never recreate the
        // second check after a deliberate removal or overwrite a custom plan.
        guard list.count == 1, let mirror = list.first, mirror.isBathroomMirror,
            mirror.active, mirror.block, mirror.minutes == 360, mirror.days == Set(1...7),
            let bytes = defaults.data(forKey: "morningPlan"),
            let plan = try? JSONDecoder().decode(MorningPlan.self, from: bytes),
            plan == MorningPlan(for: mirror)
        else {
            if !list.isEmpty { defaults.set(true, forKey: journalVersion) }
            return list
        }
        var journal = Habit.whoopJournal
        journal.armed = mirror.armed ?? mirror.boundary(now)
        let pair = [mirror, journal]
        do { try save(pair, to: defaults) } catch { return list }
        defaults.set(true, forKey: journalVersion)
        return pair
    }

    private static func loadMirror(from defaults: UserDefaults, at now: Date) -> [Habit] {
        let decoder = JSONDecoder()
        let saved = defaults.data(forKey: "habits")
        let list = saved.flatMap { try? decoder.decode([Habit].self, from: $0) }
        guard saved == nil || list != nil else { return [] }  // Never overwrite unreadable preferences.
        if let list {
            guard !defaults.bool(forKey: mirrorVersion) else { return list }
            let planBytes = defaults.data(forKey: "morningPlan")
            let plan = planBytes.flatMap { try? decoder.decode(MorningPlan.self, from: $0) }
            guard list.count == 1, let old = list.first, old.isLegacyMorning,
                planBytes == nil || (plan?.habitID == old.id && plan?.method == .direct && plan?.alarm == false)
            else {
                defaults.set(true, forKey: mirrorVersion)
                return list
            }
            // A distinct task keeps today's brushing entry intact. Its photo must
            // never unlock the mirror check, even if both happen on the same day.
            defaults.set(saved, forKey: previousMorning)
        } else if defaults.double(forKey: "verified") > 0 {
            // The earliest build predates the habits array. Keep that check-in
            // in brushing history without treating it as mirror evidence.
            var old = Habit.brushing
            old.completed = Date(timeIntervalSince1970: defaults.double(forKey: "verified"))
            old.active = false
            defaults.set(try? JSONEncoder().encode([old]), forKey: previousMorning)
        }
        var first = Habit.bathroomMirror
        first.armed = first.boundary(now)
        do {
            let plan = try JSONEncoder().encode(MorningPlan(for: first))
            try save([first], to: defaults)
            defaults.set(plan, forKey: "morningPlan")
            defaults.removeObject(forKey: "morningArrival")
        } catch { return list ?? [first] }
        return [first]
    }
    static func save(_ list: [Habit], to defaults: UserDefaults = prefs) throws {
        defaults.set(try JSONEncoder().encode(list), forKey: "habits")
        defaults.set(true, forKey: mirrorVersion)
    }
}

extension Routine {
    /// Explicit setup for an existing personal installation. Ordinary launches
    /// and later edits (including Pause) do not change the user's switches.
    static func enableSharedMorning(_ list: [Habit], at date: Date) -> [Habit] {
        guard list.count == 2, let photo = list.first(where: \.isBathroomMirror),
              let journal = list.first(where: { $0.proof == .whoop }),
              photo.days == journal.days, photo.minutes == journal.minutes else { return list }
        return list.map { task in
            var enabled = task
            enabled.active = true
            enabled.block = true
            enabled.armed = enabled.boundary(date)
            return enabled
        }
    }

    static func aligned(_ list: [Habit], to wake: Habit, at now: Date) -> [Habit] {
        list.map { task in
            guard task.isWakeCheck, task.minutes != wake.minutes || task.days != wake.days else { return task }
            var copy = task
            copy.hour = wake.hour
            copy.minute = wake.minute
            copy.days = wake.days
            copy.reconcile(previous: task, at: now)
            return copy
        }
    }
    static func required(in list: [Habit], at date: Date) -> Habit? {
        list.filter { $0.blocks(date) }.min { $0.start(date) < $1.start(date) }
    }
}
