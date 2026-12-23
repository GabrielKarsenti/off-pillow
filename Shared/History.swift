import Foundation

/// Keep the civil day of the scheduled start when travelling. An 01:00 finish
/// for yesterday's evening routine belongs to yesterday, even across DST.
enum LocalDay {
    static func key(_ date: Date, in calendar: Calendar = .current) -> Int {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return parts.year! * 10_000 + parts.month! * 100 + parts.day!
    }
    static func date(_ key: Int, in calendar: Calendar = .current) -> Date {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian.date(from: DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100))!
    }
    static func minute(_ date: Date, in c: Calendar = .current) -> Int {
        c.component(.hour, from: date) * 60 + c.component(.minute, from: date)
    }
}

struct Visit: Codable, Identifiable, Equatable {
    let habitID: UUID
    let day: Int
    let start: Date
    let end: Date
    let scheduled: Int
    let title: String
    let symbol: String
    let color: Int
    let proof: Proof
    var completed: Date?
    var clock: Int?
    var seconds: Int
    var morning: MorningTrace?
    var note: String?
    var goalMinutes: Int?
    var metGoal: Bool? {
        guard let goalMinutes, let completed else { return nil }
        return completed.timeIntervalSince(start) <= Double(goalMinutes * 60)
    }
    var id: String { "\(habitID.uuidString)/\(day)" }
    func missed(_ now: Date) -> Bool { completed == nil && end <= now }

    init(
        _ habit: Habit, at time: Date, completion: Date? = nil, seconds: Int = 0,
        calendar c: Calendar = .current
    ) {
        habitID = habit.id
        start = habit.start(time, calendar: c)
        end = habit.end(time, calendar: c)
        day = LocalDay.key(start, in: c)
        scheduled = habit.minutes
        title = habit.title
        symbol = habit.symbol
        color = habit.color
        proof = habit.proof
        goalMinutes = habit.goalMinutes
        self.completed = completion
        clock = completion.map { LocalDay.minute($0, in: c) }
        self.seconds = seconds
    }
}

struct ReturnCount: Codable, Equatable {
    var day: Int
    var habitID: UUID
    var count: Int
}

struct Journal: Codable, Equatable {
    private(set) var visits = [Visit]()
    private(set) var returns = [ReturnCount]()
    private(set) var cursor: Date?
    private(set) var since: Date?
    private var laterToday: [UUID]?

    /// Called at launch, at a reset and on both sides of a schedule edit. Only
    /// infer missed slots during the time a known schedule was being tracked.
    mutating func sync(_ habits: [Habit], at now: Date, calendar c: Calendar = .current) {
        if since == nil { since = now }
        visits.removeAll { $0.completed == nil && $0.end > now }
        var known = Set(visits.map(\.id))
        for h in habits {
            // The 1.0 build only retained its most recent check-in.
            if let date = h.completed, date <= now,
                !visits.contains(where: { $0.habitID == h.id && $0.completed == date })
            {
                record(h, at: date, seconds: h.proof == .timer ? h.duration : 0, calendar: c)
                known.insert(Visit(h, at: date, calendar: c).id)
                since = min(since ?? date, date)
            }
            guard h.active, !h.days.isEmpty else { continue }
            if let cursor, cursor < now {
                // A pending row from the previous launch already contains the
                // first slot. Reconstruct any intervening days the app was closed.
                var day = c.startOfDay(for: cursor)
                let today = c.startOfDay(for: now)
                while day < today {
                    let start = h.boundary(day, calendar: c)
                    if start > cursor && h.days.contains(c.component(.weekday, from: day)) {
                        let visit = Visit(h, at: start, calendar: c)
                        if visit.end <= now && known.insert(visit.id).inserted {
                            visits.append(visit)
                        }
                    }
                    guard let next = c.date(byAdding: .day, value: 1, to: day), next > day else { break }
                    day = next
                }
            }
            if h.open(now, calendar: c), !h.done(now, calendar: c) {
                let visit = Visit(h, at: now, calendar: c)
                if known.insert(visit.id).inserted { visits.append(visit) }
            }
        }
        visits.sort { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
        laterToday = habits.filter { h in
            h.active && h.days.contains(c.component(.weekday, from: now)) && h.boundary(now, calendar: c) > now
        }.map(\.id)
        cursor = now
    }

    mutating func record(
        _ habit: Habit, at time: Date, seconds: Int, morning: MorningTrace? = nil, calendar c: Calendar = .current
    ) {
        var visit = Visit(habit, at: time, completion: time, seconds: seconds, calendar: c)
        visit.morning = morning
        if let index = visits.firstIndex(where: { $0.id == visit.id }) {
            visit.note = visits[index].note
            visits[index] = visit
        } else {
            visits.append(visit)
        }
    }
    mutating func undo(_ habit: Habit) {
        guard let finished = habit.completed else { return }
        visits.removeAll { $0.habitID == habit.id && $0.completed == finished }
    }
    @discardableResult
    mutating func answerMorning(_ answer: StayAnswer, for id: String, at now: Date) -> Bool {
        guard let i = visits.firstIndex(where: { $0.id == id && $0.completed != nil }),
            visits[i].morning?.canAnswer(at: now, end: visits[i].end) == true
        else { return false }
        visits[i].morning?.answer = answer
        visits[i].morning?.answeredAt = now
        return true
    }
    mutating func setNote(_ text: String, for id: String) {
        guard let index = visits.firstIndex(where: { $0.id == id && $0.completed != nil }) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        visits[index].note = trimmed.isEmpty ? nil : String(trimmed.prefix(1000))
    }
    mutating func recordReturn(to habit: Habit, at time: Date, calendar c: Calendar = .current) {
        let day = LocalDay.key(time, in: c)
        if let i = returns.lastIndex(where: { $0.day == day && $0.habitID == habit.id }) {
            returns[i].count += 1
        } else {
            returns.append(ReturnCount(day: day, habitID: habit.id, count: 1))
        }
    }

    func report(now: Date, days: Int? = nil, habitID: UUID? = nil, calendar c: Calendar = .current) -> Report {
        let first = days.map { LocalDay.key(c.date(byAdding: .day, value: 1 - max(1, $0), to: now)!, in: c) } ?? 0
        let last = LocalDay.key(now, in: c)
        func include(_ day: Int, _ id: UUID) -> Bool {
            day >= first && day <= last && (habitID == nil || id == habitID)
        }
        let scheduled = laterToday?.contains { habitID == nil || habitID == $0 } ?? false
        return Report(
            now: now, visits: visits.filter { include($0.day, $0.habitID) },
            returnCounts: returns.filter { include($0.day, $0.habitID) },
            incompleteDay: scheduled ? last : nil)
    }
}

/// The app keeps the journal out of the lightweight settings that Shortcuts
/// reads. The original "habits" defaults continue to drive the redirect decision.
struct JournalFile {
    let url: URL
    init(root: URL? = nil) {
        let base = root ?? URL.applicationSupportDirectory
        #if DEBUG
        let test = ProcessInfo.processInfo.environment["BRUSH_TEST_SUITE"].flatMap { UUID(uuidString: $0) }
        let folder = test?.uuidString ?? "Brush"
        #else
        let folder = "Brush"
        #endif
        url = base.appendingPathComponent(folder, isDirectory: true).appendingPathComponent("journal-v1.json")
    }
    func read() throws -> Journal {
        do { return try JSONDecoder().decode(Journal.self, from: Data(contentsOf: url)) } catch CocoaError
            .fileReadNoSuchFile
        { return Journal() }
    }
    func save(_ journal: Journal) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(journal).write(to: url, options: .atomic)
    }
}

struct Report {
    let now: Date
    let visits: [Visit]
    var returnCounts: [ReturnCount] = []
    var returns: Int { returnCounts.reduce(0) { $0 + $1.count } }
    var daysWithReturns: Int { Set(returnCounts.map(\.day)).count }
    var incompleteDay: Int?
    var goalResults: (met: Int, total: Int) {
        let checks = visits.filter { $0.goalMinutes != nil && ($0.completed != nil || $0.missed(now)) }
        return (checks.filter { $0.metGoal == true }.count, checks.count)
    }
    func weekday(_ weekday: Int, calendar c: Calendar = .current) -> Report {
        let rows = visits.filter { c.component(.weekday, from: LocalDay.date($0.day, in: c)) == weekday }
        let redirects = returnCounts.filter { c.component(.weekday, from: LocalDay.date($0.day, in: c)) == weekday }
        return Report(now: now, visits: rows, returnCounts: redirects)
    }
    struct Bin: Identifiable {
        let id: Int
        let lastDay: Int
        let start: Date
        let end: Date
        let label: String
        let report: Report
    }
    /// All chart modes share inclusive date boundaries. Each civil day belongs
    /// to one bin, including 23/25-hour days and days with only a redirect.
    func bins(days: Int, calendar c: Calendar = .current) -> [Bin] {
        let today = c.startOfDay(for: now)
        let current = LocalDay.key(today, in: c)
        let first = min(visits.map(\.day).min() ?? current, returnCounts.map(\.day).min() ?? current)
        let tracked = (c.dateComponents([.day], from: LocalDay.date(first, in: c), to: today).day ?? 0) + 1
        let length = max(7, days == 0 ? tracked : days)
        let count = length == 30 ? 6 : min(length, 9)
        guard let start = c.date(byAdding: .day, value: 1 - length, to: today) else { return [] }
        return (0..<count).compactMap { i in
            guard let low = c.date(byAdding: .day, value: i * length / count, to: start),
                let high = c.date(byAdding: .day, value: (i + 1) * length / count - 1, to: start)
            else { return nil }
            let from = LocalDay.key(low, in: c)
            let to = LocalDay.key(high, in: c)
            let rows = visits.filter { from...to ~= $0.day }
            let redirects = returnCounts.filter { from...to ~= $0.day }
            let label =
                length == 7
                ? c.shortWeekdaySymbols[c.component(.weekday, from: low) - 1]
                : String(format: "%d/%d", (from / 100) % 100, from % 100)
            return Bin(
                id: from, lastDay: to, start: low, end: high, label: label,
                report: Report(
                    now: now, visits: rows, returnCounts: redirects,
                    incompleteDay: incompleteDay))
        }
    }
    var finished: [Visit] { visits.filter { $0.completed != nil } }
    var missed: Int { visits.filter { $0.missed(now) }.count }
    var pending: Int { visits.count - finished.count - missed }
    var seconds: Int { finished.reduce(0) { $0 + $1.seconds } }
    var rate: Double? {
        let count = finished.count
        let total = count + missed
        return total == 0 ? nil : Double(count) / Double(total)
    }
    var grouped: [Int: [Visit]] { Dictionary(grouping: visits, by: \.day) }
    var streak: (current: Int, best: Int) {
        var current = 0
        var best = 0
        let days = grouped
        for key in days.keys.sorted() {
            let slots = days[key]!
            if slots.contains(where: { $0.missed(now) }) {
                current = 0
            } else if key != incompleteDay && slots.allSatisfy({ $0.completed != nil }) {
                current += 1
                best = max(current, best)
            }
        }
        return (current, best)
    }
    var typicalDelay: Int? {
        let gaps = visits.compactMap { visit in
            visit.completed.map { max(0, $0.timeIntervalSince(visit.start)) }
        }.sorted()
        guard !gaps.isEmpty else { return nil }
        let median = (gaps[gaps.count / 2] + gaps[(gaps.count - 1) / 2]) / 2
        return Int((median / 60).rounded())
    }
    // Treat clock time as a circle so 11:55 PM and 12:05 AM average to midnight.
    var averageClock: Int? {
        let angles = finished.compactMap(\.clock).map { Double($0) * .pi / 720 }
        let x = angles.reduce(0.0) { $0 + cos($1) }
        let y = angles.reduce(0.0) { $0 + sin($1) }
        guard hypot(x, y) > 0.001 else { return nil }
        return (Int((atan2(y, x) * 720 / .pi).rounded()) + 1440) % 1440
    }
    var csv: String {
        func safe(_ field: String) -> String {
            let preventFormula =
                field.trimmingCharacters(in: .whitespacesAndNewlines).first.map { "=+-@".contains($0) } ?? false
            let plain = (preventFormula ? "'" : "") + field
            return "\"" + plain.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = [
            "Scheduled day,Routine,Method,Scheduled time,Result,Completed (UTC),Timer seconds,Goal minutes,On time,First check (UTC),First check type,First goal minutes,Travel walk,Still up response,Answered (UTC)"
        ]
        for v in visits {
            let day = String(format: "%04d-%02d-%02d", v.day / 10000, v.day / 100 % 100, v.day % 100)
            let time = String(format: "%02d:%02d", v.scheduled / 60, v.scheduled % 60)
            let result = v.completed != nil ? "Completed" : v.missed(now) ? "Missed" : "Open"
            let goal = v.goalMinutes.map(String.init) ?? ""
            let met = v.metGoal.map { $0 ? "Yes" : "No" } ?? ""
            let fields = [
                day, safe(v.title), v.proof.rawValue, time, result,
                v.completed?.ISO8601Format() ?? "", String(v.seconds), goal, met,
            ]
            let wakeFields: [String] = [
                v.morning?.first.ISO8601Format() ?? "", v.morning?.kind.label ?? "",
                v.morning?.goal.map(String.init) ?? "", v.morning.map { $0.travel ? "Yes" : "No" } ?? "",
                v.morning?.answer?.text ?? "", v.morning?.answeredAt?.ISO8601Format() ?? "",
            ]
            lines.append((fields + wakeFields).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
