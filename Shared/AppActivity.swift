import Foundation
import SQLite3

/// These are explicit inputs to a Shortcuts action. We never inspect installed apps.
enum TrackedApp: Int, CaseIterable, Identifiable, Codable {
    case instagram = 1
    case tiktok, youtube
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .instagram: "Instagram"
        case .tiktok: "TikTok"
        case .youtube: "YouTube"
        }
    }
}

struct AppEvent: Equatable {
    enum Kind: Int {
        case opened = 1
        case redirected, closed, pause
    }
    let app: TrackedApp
    let kind: Kind
    let time: Date
    var isOpen: Bool { kind == .opened || kind == .redirected }
    init(_ app: TrackedApp, _ kind: Kind, at time: Date) {
        self.app = app
        self.kind = kind
        self.time = time
    }
}

/// One open can be in flight. Never turn a missing close, a redirect, or
/// overnight inactivity into hours of screen time. Use absolute seconds
/// for duration, local calendar boundaries for attribution.
struct AppReport: Sendable {
    struct Row: Identifiable {
        let app: TrackedApp
        var id: Int { app.id }
        var opens = 0
        var attempts = 0
        var seconds: TimeInterval = 0
        var pairs = 0
        var hasOpenAction = false
        var hasCloseAction = false
        var estimated: Int? { pairs > 0 ? Int(seconds.rounded()) : nil }
    }

    struct Entry: Identifiable {
        let id: Int
        let event: AppEvent
        var end: Date?
        var counted: TimeInterval?
        var tooLong = false
        var duration: TimeInterval? { end.map { $0.timeIntervalSince(event.time) } }
    }
    let entries: [Entry]

    struct MorningOrder {
        let observed: Int
        let finishedFirst: Int
    }
    /// Use only dates with an observed wake task finish and a named morning
    /// open. A day without signals never counts as a phone-free morning.
    func morningOrder(in visits: [Visit], calendar c: Calendar = .current) -> MorningOrder {
        var finishes = [Int: Date]()
        for visit in visits where visit.morning != nil && visit.scheduled < 12 * 60 {
            guard let finished = visit.completed, LocalDay.key(finished, in: c) == visit.day else { continue }
            finishes[visit.day] = min(finishes[visit.day] ?? finished, finished)
        }
        var seen = 0
        var ahead = 0
        for item in firstByMorning {
            guard let finish = finishes[LocalDay.key(item.time, in: c)] else { continue }
            seen += 1
            if finish < item.time { ahead += 1 }
        }
        return MorningOrder(observed: seen, finishedFirst: ahead)
    }

    static let longest: TimeInterval = 4 * 3600
    let days: Int
    let rows: [Row]
    let firstByMorning: [AppEvent]
    let hours: [Int]
    let totalPaired: TimeInterval
    let completedPairs: Int
    let unpaired: Int
    let latest: AppEvent?
    let earliest: Date?
    var totalOpens: Int { rows.reduce(0) { $0 + $1.opens } }
    var attempts: Int { rows.reduce(0) { $0 + $1.attempts } }
    var estimated: Int? {
        rows.contains(where: { $0.pairs > 0 }) ? Int(rows.reduce(0) { $0 + $1.seconds }.rounded()) : nil
    }
    var average: Int? { completedPairs == 0 ? nil : Int((totalPaired / Double(completedPairs)).rounded()) }
    var mostOpened: [TrackedApp] {
        guard let best = rows.map(\.opens).max(), best > 0 else { return [] }
        return rows.filter { $0.opens == best }.map(\.app)
    }
    var busiest: [Int] {
        guard let best = hours.max(), best > 0 else { return [] }
        return hours.indices.filter { hours[$0] == best }
    }

    init(_ data: [AppEvent], through now: Date, days: Int, calendar c: Calendar = .current) {
        self.days = max(1, days)
        let floor = c.date(byAdding: .day, value: 1 - self.days, to: c.startOfDay(for: now))!
        let history = data.filter { $0.time <= now }.sorted { $0.time < $1.time }
        earliest = history.first(where: { $0.kind != .pause })?.time
        var lastEvent: AppEvent?
        var previous: AppEvent?
        var sessions = [Entry]()
        var first = [AppEvent]()
        var buckets = Array(repeating: 0, count: 24)
        var table = Dictionary(uniqueKeysWithValues: TrackedApp.allCases.map { ($0, Row(app: $0)) })
        var pending: AppEvent?
        var sum: TimeInterval = 0
        var count = 0
        var matchedInRange = 0
        var lastDay: Date?
        for (index, item) in history.enumerated() {
            if item.kind == .pause {
                previous = nil
                pending = nil
                continue
            }
            if item.isOpen {
                table[item.app]?.hasOpenAction = true
                // Some shortcuts can deliver the same open twice in quick succession.
                if let last = previous, last.kind == item.kind, last.app == item.app,
                    item.time.timeIntervalSince(last.time) < 1.5
                {
                    continue
                }
                pending = item.kind == .opened ? item : nil
                if item.time >= floor {
                    sessions.append(.init(id: index, event: item))
                    table[item.app]?.opens += 1
                    if item.kind == .redirected { table[item.app]?.attempts += 1 }
                    let hour = c.component(.hour, from: item.time)
                    buckets[hour] += 1
                    let day = c.startOfDay(for: item.time)
                    if (4..<12).contains(hour), day != lastDay {
                        first.append(item)
                        lastDay = day
                    }
                }
            } else {
                table[item.app]?.hasCloseAction = true
                if let start = pending, start.app == item.app {
                    pending = nil
                    let duration = item.time.timeIntervalSince(start.time)
                    if duration > Self.longest && start.time >= floor, let last = sessions.indices.last {
                        sessions[last].tooLong = true
                    }
                    if duration > 0 && duration <= Self.longest && item.time > floor {
                        let counted = item.time.timeIntervalSince(max(start.time, floor))
                        if start.time < floor {
                            sessions.append(.init(id: index, event: start, end: item.time, counted: counted))
                        } else if let last = sessions.indices.last {
                            sessions[last].end = item.time
                            sessions[last].counted = counted
                        }
                        table[item.app]?.seconds += counted
                        table[item.app]?.pairs += 1
                        // A session spanning midnight contributes only its portion in
                        // this range to usage. The average uses whole sessions ending here.
                        sum += duration
                        count += 1
                        if start.time >= floor { matchedInRange += 1 }
                    }
                }
            }
            previous = item
            lastEvent = item
        }
        entries = sessions.reversed()
        latest = lastEvent
        firstByMorning = first.reversed()
        hours = buckets
        rows = TrackedApp.allCases.compactMap { table[$0] }
        totalPaired = sum
        completedPairs = count
        unpaired = max(0, rows.reduce(0) { $0 + $1.opens - $1.attempts } - matchedInRange)
    }
}

/// Compute every range from the same instant and the same ordered events.
/// Switching the segmented control is a lookup, even with a full ledger.
struct AppPeriods: Sendable {
    let through: Date
    let today, week, month, previous: AppReport
    init(_ history: [AppEvent], through now: Date, calendar c: Calendar = .current) {
        through = now
        let prior = c.date(byAdding: .day, value: -7, to: now)!
        today = AppReport(history, through: now, days: 1, calendar: c)
        week = AppReport(history, through: now, days: 7, calendar: c)
        month = AppReport(history, through: now, days: 30, calendar: c)
        previous = AppReport(history, through: prior, days: 7, calendar: c)
    }

    subscript(days: Int) -> AppReport {
        switch days {
        case 7: week
        case 30: month
        default: today
        }
    }
}

/// Keep both SQLite and session matching off the main actor, including when
/// a new Shortcuts event arrives during a gesture or a sheet transition.
actor ActivityReader {
    func read(through now: Date, ledger: AppLedger = AppLedger()) throws -> AppPeriods {
        try Task.checkCancellation()
        let events = try ledger.events(now: now)
        try Task.checkCancellation()
        return AppPeriods(events, through: now)
    }
}

/// Tiny app-private event ledger. A single INSERT is atomic even if another
/// Shortcuts action runs while the dashboard is loading. No photos, payloads,
/// URLs, titles or individual routine names enter this file.
struct AppLedger {
    let url: URL
    static let retainedDays = 35
    enum Problem: Error { case database }
    init(root: URL? = nil) {
        let parent = JournalFile(root: root).url.deletingLastPathComponent()
        url = parent.appendingPathComponent("AppActivity", isDirectory: true).appendingPathComponent(
            "activity.sqlite")
    }
    private func withStore<T>(now: Date, _ work: (OpaquePointer) throws -> T) throws -> T {
        var folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #endif
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(
            url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        defer { if let db { sqlite3_close(db) } }
        guard opened == SQLITE_OK, let db else { throw Problem.database }
        sqlite3_busy_timeout(db, 350)
        let c = Calendar.current
        let oldest = c.date(byAdding: .day, value: 1 - Self.retainedDays, to: c.startOfDay(for: now))!
        let sql = """
            PRAGMA secure_delete = ON;
            CREATE TABLE IF NOT EXISTS event (time REAL NOT NULL, app INTEGER NOT NULL, kind INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS time_index ON event(time);
            DELETE FROM event WHERE time < \(oldest.timeIntervalSince1970);
            """
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw Problem.database }
        return try work(db)
    }
    func append(_ item: AppEvent) throws {
        try withStore(now: item.time) { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard
                sqlite3_prepare_v2(db, "INSERT INTO event(time,app,kind) VALUES(?,?,?)", -1, &statement, nil)
                    == SQLITE_OK,
                sqlite3_bind_double(statement, 1, item.time.timeIntervalSince1970) == SQLITE_OK,
                sqlite3_bind_int(statement, 2, Int32(item.app.rawValue)) == SQLITE_OK,
                sqlite3_bind_int(statement, 3, Int32(item.kind.rawValue)) == SQLITE_OK,
                sqlite3_step(statement) == SQLITE_DONE
            else { throw Problem.database }
        }
    }
    func events(now: Date) throws -> [AppEvent] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try withStore(now: now) { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard
                sqlite3_prepare_v2(db, "SELECT time,app,kind FROM event ORDER BY time,rowid", -1, &statement, nil)
                    == SQLITE_OK
            else { throw Problem.database }
            var result = [AppEvent]()
            while true {
                let code = sqlite3_step(statement)
                if code == SQLITE_DONE { return result }
                guard code == SQLITE_ROW, let name = TrackedApp(rawValue: Int(sqlite3_column_int(statement, 1))),
                    let kind = AppEvent.Kind(rawValue: Int(sqlite3_column_int(statement, 2)))
                else { throw Problem.database }
                result.append(
                    .init(name, kind, at: Date(timeIntervalSince1970: sqlite3_column_double(statement, 0))))
            }
        }
    }
    func clear(now: Date) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try withStore(now: now) { db in
            guard sqlite3_exec(db, "DELETE FROM event", nil, nil, nil) == SQLITE_OK else { throw Problem.database }
        }
    }
}
