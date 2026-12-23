import Foundation

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/New_York")!
var h = Habit.brushing
for (month, day) in [(3, 14), (11, 7), (12, 15)] {
    let six = cal.date(from: .init(year: 2027, month: month, day: day, hour: 6))!
    let before = h.start(six.addingTimeInterval(-1), calendar: cal)
    precondition(cal.component(.hour, from: before) == 6)
    precondition(cal.component(.day, from: before) == day - 1)
    precondition(h.start(six, calendar: cal) == six)
    precondition(h.next(before, calendar: cal) == six)
    h.completed = before
    precondition(h.done(six.addingTimeInterval(-1), calendar: cal))
    precondition(!h.done(six, calendar: cal))
}
h.days = [2, 4]
h.hour = 16
h.minute = 45
let monday = cal.date(from: .init(year: 2026, month: 12, day: 14, hour: 16, minute: 45))!
precondition(!h.due(monday.addingTimeInterval(-1), calendar: cal))
precondition(h.due(monday, calendar: cal))
precondition(h.due(monday.addingTimeInterval(36000), calendar: cal))
precondition(!h.due(monday.addingTimeInterval(86400), calendar: cal))
precondition(h.next(monday, calendar: cal) == monday.addingTimeInterval(172800))
precondition(h.notificationCount == 2)
var timer = Habit(title: "Focus", proof: .timer, duration: 600)
let start = Date()
timer.started = start
timer.armed = start
precondition(timer.deadline(start) == start.addingTimeInterval(600))
precondition(timer.blocks(start))
timer.completed = start
precondition(!timer.blocks(start))
var edit = timer
edit.title = "Study"
edit.reconcile(previous: timer, at: start)
precondition(edit.completed == nil && edit.started == nil)
let data = try JSONEncoder().encode([timer, h])
let result = try JSONDecoder().decode([Habit].self, from: data)
precondition(result == [timer, h])
print("DST, scheduling, check-ins, timer, blocking state and persistence passed")
var morning = Habit.brushing
let six = morning.boundary(.now)
morning.armed = six
precondition(Routine.required(in: [morning], at: six.addingTimeInterval(-1)) == nil)
precondition(Routine.required(in: [morning], at: six) == morning)
var other = morning
other.id = UUID()
other.block = false
morning.completed = six
precondition(Routine.required(in: [morning, other], at: six) == nil)
other.block = true
precondition(Routine.required(in: [morning, other], at: six) == other)
other.active = false
precondition(Routine.required(in: [morning, other], at: six) == nil)
precondition(Routine.required(in: [morning], at: morning.next(six)) == morning)
print("Redirect checks passed")

// Exercise a cold Shortcuts read and the persisted plan in a private preferences suite.
func checkMirrorUpgrade(_ initial: [String: Any], at now: Date) throws {
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    for key in ["habits", "morningPlan", "verified"] { defaults.set(initial[key], forKey: key) }
    let migrated = Routine.load(from: defaults, at: now)
    precondition(migrated.count == 2)
    var mirror = migrated[0]
    var journal = migrated[1]
    precondition(journal.id != mirror.id && journal.proof == .whoop)
    precondition(journal.active && journal.block && journal.minutes == 360 && journal.days == Set(1...7))
    precondition(journal.armed == mirror.armed && !journal.notify && journal.goalMinutes == nil)
    precondition(!journal.selfie && !journal.isTimer && !journal.done(now))
    precondition(mirror.isBathroomMirror && !mirror.selfie && !mirror.hasGuide && !mirror.isTimer)
    precondition(mirror.minutes == 360 && mirror.days == Set(1...7))
    precondition(mirror.active && mirror.block && mirror.notificationCount == 0 && mirror.goalMinutes == nil)
    precondition(mirror.completed == nil && mirror.started == nil && mirror.pausedAt == nil)
    let plan = try JSONDecoder().decode(MorningPlan.self, from: defaults.data(forKey: "morningPlan")!)
    precondition(plan.habitID == mirror.id && plan.ready && plan.method == .direct && plan.goal == nil)
    precondition(plan.destination == "Bathroom mirror" && !plan.alarm && plan.followUp == 0)
    precondition(mirror.armed == mirror.boundary(now))
    precondition(Routine.load(from: defaults, at: now) == migrated)
    if let bytes = initial["habits"] as? Data {
        let previous = try JSONDecoder().decode([Habit].self, from: bytes)
        precondition(previous[0].id != mirror.id && defaults.data(forKey: Routine.previousMorning) == bytes)
        var log = Journal()
        log.sync(previous, at: now)
        let saved = log.visits.filter { $0.completed != nil }
        log.sync([mirror], at: now)
        log.sync([mirror], at: now)
        precondition(saved == log.visits.filter { $0.completed != nil })
    }
    var date = mirror.boundary(now)
    precondition(!mirror.open(date.addingTimeInterval(-1)) && !mirror.blocks(date.addingTimeInterval(-1)))
    precondition(!journal.open(date.addingTimeInterval(-1)) && !journal.blocks(date.addingTimeInterval(-1)))
    let calendar = Calendar.current
    for offset in 0..<366 {
        let nextReset = mirror.next(date)
        precondition(LocalDay.minute(date) == 360 && LocalDay.minute(nextReset) == 360)
        precondition(mirror.open(date) && Routine.required(in: [mirror], at: date) == mirror)
        let midnight = calendar.startOfDay(for: nextReset)
        let beforeMidnight = midnight.addingTimeInterval(-1)
        precondition(mirror.end(date) == midnight && journal.end(date) == midnight)
        for early in [midnight, midnight.addingTimeInterval(360), nextReset.addingTimeInterval(-1)] {
            precondition(!mirror.open(early) && !journal.open(early))
            precondition(Routine.required(in: [mirror, journal], at: early) == nil)
            precondition(!mirror.acceptsCapture(opened: beforeMidnight, at: early))
            precondition(!journal.acceptsJournal(day: journal.journalDate(early), started: early, at: early))
        }
        var ringing = plan
        ringing.alarm = true
        precondition(!ringing.wantsMirrorPulse(for: mirror, enabledAt: date, now: midnight))
        let before = date.addingTimeInterval(-1)
        precondition(!plan.wantsMirrorPulse(for: mirror, enabledAt: before, now: date))
        precondition(!ringing.wantsMirrorPulse(for: mirror, enabledAt: nil, now: date))
        precondition(!ringing.wantsMirrorPulse(for: mirror, enabledAt: before, now: before))
        precondition(!ringing.wantsMirrorPulse(for: mirror, enabledAt: date.addingTimeInterval(1), now: beforeMidnight))
        precondition(ringing.wantsMirrorPulse(for: mirror, enabledAt: before, now: date))
        precondition(ringing.wantsMirrorPulse(for: mirror, enabledAt: before, now: beforeMidnight))
        precondition(!ringing.wantsMirrorPulse(for: journal, enabledAt: before, now: date))
        var pausedMirror = mirror
        pausedMirror.active = false
        precondition(!ringing.wantsMirrorPulse(for: pausedMirror, enabledAt: before, now: date))
        let entry = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: date))!
        precondition(journal.journalDate(date) == entry && journal.journalDate(beforeMidnight) == entry)
        precondition(journal.acceptsJournal(day: entry, started: date, at: beforeMidnight))
        precondition(!journal.acceptsJournal(day: entry, started: date, at: nextReset))
        precondition(!journal.acceptsJournal(day: journal.journalDate(nextReset), started: date, at: nextReset))
        precondition(!journal.acceptsJournal(day: calendar.startOfDay(for: date), started: date, at: date))
        precondition(!mirror.acceptsJournal(day: entry, started: date, at: date))
        precondition(!journal.acceptsCapture(opened: date, at: date))
        precondition(mirror.blocks(date) && journal.blocks(date))
        let expected = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: entry)
        func matches(_ isJournal: Bool = true, years: Int = 0, months: Int = 0, days: Int = 0,
                     greenDot: Bool = true, saved: Bool = false) -> Bool {
            Habit.matchesJournal(entry, isJournal: isJournal, year: expected.year! + years,
                month: expected.month! + months, savedDay: expected.day! + days, greenDot: greenDot, saved: saved)
        }
        precondition(matches() && matches(greenDot: false, saved: true))
        precondition(!matches(false) && !matches(greenDot: false))
        precondition(!matches(years: -1) && !matches(months: 1) && !matches(days: 1))
        precondition(mirror.blocks(beforeMidnight) && !mirror.done(beforeMidnight))
        let photo = offset.isMultiple(of: 2) ? date : beforeMidnight
        precondition(mirror.goal(photo) == nil && mirror.acceptsCapture(opened: date, at: photo))
        precondition(!mirror.acceptsCapture(opened: nil, at: photo))
        precondition(!mirror.acceptsCapture(opened: beforeMidnight, at: nextReset))
        let trace = MorningTrace(plan: plan, arrival: nil, habit: mirror, finished: photo)!
        var visit = Visit(mirror, at: photo, completion: photo)
        visit.morning = trace
        let stats = MorningSummary(visits: [visit])
        precondition(trace.goal == nil && visit.metGoal == nil && stats.withGoal == 0 && stats.total == 1)
        var journalFirst = journal
        journalFirst.completed = photo
        precondition(ringing.wantsMirrorPulse(for: mirror, enabledAt: before, now: photo))
        precondition(Routine.required(in: [mirror, journalFirst], at: photo) == mirror)
        mirror.completed = photo
        precondition(!ringing.wantsMirrorPulse(for: mirror, enabledAt: before, now: photo))
        precondition(ringing.wantsMirrorPulse(for: mirror, enabledAt: before, now: nextReset))
        precondition(Routine.required(in: [mirror, journal], at: photo) == journal)
        journal = journalFirst
        precondition(!journal.acceptsJournal(day: entry, started: date, at: photo))
        try Routine.save([mirror, journal], to: defaults)
        let reopened = Routine.load(from: defaults, at: photo)
        precondition(reopened == [mirror, journal] && Routine.required(in: reopened, at: photo) == nil)
        precondition(Routine.required(in: reopened, at: beforeMidnight) == nil && journal.blocks(nextReset))
        precondition(!mirror.blocks(beforeMidnight) && !mirror.done(nextReset) && mirror.blocks(nextReset))
        date = nextReset
    }
    try Routine.save([mirror], to: defaults)
    precondition(Routine.load(from: defaults, at: date) == [mirror])
    defaults.removeObject(forKey: Routine.journalVersion) // Installed build 8 with a real mirror check-in.
    precondition(Routine.load(from: defaults, at: date).first == mirror)
    precondition(Routine.load(from: defaults, at: date).last?.proof == .whoop)
    let explicit = Habit.brushing
    try Routine.save([explicit], to: defaults)
    precondition(Routine.load(from: defaults, at: date) == [explicit])
}
do {
    let now = Date()
    try checkMirrorUpgrade(["verified": now.timeIntervalSince1970], at: now)
    for hour in [6, 8] {
        var old = Habit.brushing
        old.hour = hour
        old.completed = now
        old.started = now.addingTimeInterval(-120)
        old.armed = old.start(now)
        let data: [String: Any] = [
            "habits": try JSONEncoder().encode([old]),
            "morningPlan": try JSONEncoder().encode(MorningPlan(for: old)),
        ]
        try checkMirrorUpgrade(data, at: now)
    }
    let suite = UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    var paused = Habit.brushing
    paused.active = false
    var custom = Habit.brushing
    custom.evidence = "My own custom routine."
    let cases: [[Habit]] = [[], [paused], [custom], [Habit.brushing, custom], [.bathroomMirror]]
    for tasks in cases {
        prefs.removeObject(forKey: Routine.mirrorVersion)
        prefs.set(try JSONEncoder().encode(tasks), forKey: "habits")
        precondition(Routine.load(from: prefs, at: now) == tasks)
    }
    let unreadable = Data([0, 1, 2])
    prefs.set(unreadable, forKey: "habits")
    precondition(Routine.load(from: prefs, at: now).isEmpty && prefs.data(forKey: "habits") == unreadable)
    print(
        "Fresh, brushing and mirror upgrades passed 366 local resets, alarm vibration, both orders, WHOOP dates, evidence, history and custom routines"
    )
}

func local(_ day: Int, _ hour: Int = 6, _ minute: Int = 0) -> Date {
    cal.date(from: .init(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}
var daily = Habit.brushing
daily.armed = local(14)
var journal = Journal()
journal.sync([daily], at: local(14), calendar: cal)
precondition(journal.visits.count == 1 && journal.report(now: local(14)).rate == nil)
daily.completed = local(14, 11, 33)
journal.sync([daily], at: local(14, 12), calendar: cal)
journal.sync([daily], at: local(15, 5), calendar: cal)
precondition(journal.visits.count == 1 && journal.visits[0].clock == 693)
precondition(journal.report(now: local(15, 5)).streak.current == 1)
journal.sync([daily], at: local(15), calendar: cal)
precondition(journal.report(now: local(15)).pending == 1 && journal.report(now: local(15)).rate == 1)
journal.sync([daily], at: local(18), calendar: cal)
let gap = journal.report(now: local(18))
precondition(gap.missed == 3 && gap.finished.count == 1 && gap.rate == 0.25)
precondition(gap.streak.current == 0 && gap.streak.best == 1 && gap.typicalDelay == 333)
precondition(journal.report(now: local(18), days: 2, calendar: cal).missed == 1)
daily.completed = local(18, 7)
journal.record(daily, at: daily.completed!, seconds: 120, calendar: cal)
journal.sync([daily], at: local(18, 8), calendar: cal)
journal.setNote("  Good   ", for: journal.visits.last!.id)
journal.recordReturn(to: daily, at: local(18, 8))
journal.recordReturn(to: daily, at: local(18, 9))
precondition(journal.visits.last!.note == "Good")
precondition(journal.report(now: local(18, 10)).seconds == 120)
precondition(journal.report(now: local(18, 10)).returns == 2)
precondition(!journal.report(now: local(18, 10)).csv.contains("Good"))
let storage = JournalFile(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
defer {
    try? FileManager.default.removeItem(at: storage.url.deletingLastPathComponent().deletingLastPathComponent())
}
let old = try storage.read()
precondition(old.visits.isEmpty)
try storage.save(journal)
let saved = try storage.read()
precondition(saved == journal)
journal.undo(daily)
daily.completed = nil
journal.sync([daily], at: local(18, 9), calendar: cal)
precondition(journal.visits.count == 5 && journal.visits.last!.completed == nil)
daily.active = false
journal.sync([daily], at: local(18, 10), calendar: cal)
journal.sync([daily], at: local(26, 10), calendar: cal)
precondition(journal.visits.count == 4)
journal.sync([], at: local(27), calendar: cal)
precondition(journal.visits.count == 4)

var selective = Habit(title: "Evenings", hour: 20, days: [2, 4, 6], proof: .manual)
selective.armed = local(14, 20)
var week = Journal()
week.sync([selective], at: local(14, 15), calendar: cal)
precondition(week.visits.isEmpty)
for day in [14, 16, 18] {
    selective.completed = local(day + 1, 0, 10)
    week.sync([selective], at: local(day + 1, 1), calendar: cal)
}
precondition(week.visits.map(\.day) == [20_261_214, 20_261_216, 20_261_218])
precondition(week.report(now: local(19)).streak.current == 3)
precondition(week.report(now: local(19)).averageClock == 10)
selective.completed = local(21, 23, 50)
week.sync([selective], at: local(22), calendar: cal)
precondition(week.report(now: local(22), days: 5, calendar: cal).averageClock == 0)
precondition(week.report(now: local(22), habitID: UUID()).rate == nil)
var interval = Habit(title: "Timer", proof: .timer, duration: 90)
let t0 = interval.boundary(.now)
interval.toggleTimer(at: t0)
interval.toggleTimer(at: t0.addingTimeInterval(20))
precondition(
    interval.remaining(t0.addingTimeInterval(200)) == 70 && interval.deadline(t0.addingTimeInterval(200)) == nil)
interval.toggleTimer(at: t0.addingTimeInterval(200))
precondition(interval.remaining(t0.addingTimeInterval(269)) == 1)
precondition(interval.remaining(t0.addingTimeInterval(270)) == 0)
precondition(interval.remaining(interval.next(t0)) == nil)
interval.resetTimer()
precondition(interval.started == nil && interval.pausedAt == nil)
print("Journal migration, missing days, scheduled-day streaks, undo, notes, file, CSV and paused timers passed")
var annual = Habit.brushing
let day0 = local(16)
annual.armed = day0
var annualLog = Journal()
annualLog.sync([annual], at: day0, calendar: cal)
for offset in 1...365 {
    let next = cal.date(byAdding: .day, value: offset, to: day0)!
    let prev = cal.date(byAdding: .day, value: -1, to: next)!
    annual.completed = prev.addingTimeInterval(3600)
    precondition(annual.next(annual.completed!, calendar: cal) == next)
    precondition(annual.done(next.addingTimeInterval(-1), calendar: cal))
    precondition(!annual.done(next, calendar: cal))
    annualLog.sync([annual], at: next, calendar: cal)
}
let last = cal.date(byAdding: .day, value: 365, to: day0)!
precondition(annualLog.report(now: last).streak.current == 365)
precondition(annualLog.report(now: last).pending == 1)
print("365 consecutive 6 AM resets across both DST changes passed")

if let path = CommandLine.arguments.dropFirst().first {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    let prefs = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
    let legacy = try JSONDecoder().decode([Habit].self, from: prefs["habits"] as! Data)
    if legacy.count == 1 && legacy[0].isLegacyMorning {
        try checkMirrorUpgrade(prefs, at: Date())
        print("Verified saved \(legacy[0].hour) AM settings through a year of mirror resets in an isolated copy")
    }
    if legacy.count == 2, let mirror = legacy.first(where: { $0.isBathroomMirror }),
        let whoop = legacy.first(where: { $0.proof == .whoop }), mirror.active, whoop.active, mirror.block, whoop.block {
        let next = mirror.next(.now)
        let early = Calendar.current.startOfDay(for: next)
        if next > early {
            precondition(Routine.required(in: legacy, at: early) == nil)
            precondition(Routine.required(in: legacy, at: next.addingTimeInterval(-1)) == nil)
        }
        precondition(mirror.blocks(next) && whoop.blocks(next))
        print("Saved iPhone settings replayed. Redirect now \(Routine.required(in: legacy, at: .now) != nil). Both due at \(next.formatted()).")
    }
    var imported = Journal()
    imported.sync(legacy, at: .now)
    imported.sync(legacy, at: .now)
    for habit in legacy {
        if let date = habit.completed {
            precondition(imported.visits.filter { $0.completed == date && $0.habitID == habit.id }.count == 1)
        }
    }
    print(
        "Loaded \(legacy.count) old routines with \(imported.report(now:.now).finished.count) authentic check-ins, no duplicates"
    )
}

do {
    let cal = Calendar.current
    let midnight = cal.startOfDay(for: .now)
    var mirror = Habit.bathroomMirror
    var journal = Habit.whoopJournal
    mirror.armed = midnight.addingTimeInterval(-86400)
    journal.armed = mirror.armed
    let unrelated = Habit(title: "Evening", hour: 19, proof: .manual, block: false)
    for (hour, minute) in [(8, 45), (5, 15), (0, 0), (23, 55)] {
        var edited = mirror
        edited.hour = hour
        edited.minute = minute
        edited.reconcile(previous: mirror, at: midnight)
        let pair = Routine.aligned([journal, edited, unrelated], to: edited, at: midnight)
        let wake = edited.boundary(midnight)
        precondition(pair[0].minutes == edited.minutes && pair[2] == unrelated)
        if wake > midnight {
            precondition(Routine.required(in: pair, at: wake.addingTimeInterval(-1)) == nil)
        }
        precondition(pair[0].blocks(wake) && pair[1].blocks(wake))
        var first = pair[1]
        first.completed = wake
        precondition(Routine.required(in: [first, pair[0]], at: wake) == pair[0])
        var second = pair[0]
        second.completed = wake
        precondition(Routine.required(in: [first, second], at: wake) == nil)
    }
    print("Shared wake time passed for earlier, later, midnight and evening alarms")
}

var targeted = Habit(title: "Goal, \"example\"", proof: .manual)
targeted.goalMinutes = 30
targeted.armed = local(14, 6)
targeted.completed = local(14, 6, 30)
var later = Habit(title: "Tonight", hour: 21, proof: .manual)
later.armed = local(14, 21)
var timedLog = Journal()
timedLog.sync([targeted, later], at: local(14, 12), calendar: cal)
let morningOnly = timedLog.report(now: local(14, 12), calendar: cal)
precondition(morningOnly.streak.current == 0 && morningOnly.goalResults.met == 1)
precondition(timedLog.report(now: local(14, 12), habitID: targeted.id, calendar: cal).streak.current == 1)
precondition(morningOnly.csv.contains("\"Goal, \"\"example\"\"\""))
later.completed = local(14, 21, 10)
timedLog.sync([targeted, later], at: local(14, 22), calendar: cal)
precondition(timedLog.report(now: local(14, 22), calendar: cal).streak.current == 1)
targeted.completed = local(15, 6, 31)
timedLog.sync([targeted, later], at: local(15, 7), calendar: cal)
let split = timedLog.report(now: local(15, 7), calendar: cal)
precondition(split.goalResults == (1, 2) && split.finished.count == 3)
precondition(split.weekday(2, calendar: cal).finished.count == 2)
precondition(split.weekday(3, calendar: cal).finished.count == 1)
precondition(split.weekday(4, calendar: cal).rate == nil)
var oldBrush = Habit.brushing
oldBrush.completed = local(15, 7)
oldBrush.armed = local(11, 6)
var customBrush = oldBrush
customBrush.goalMinutes = 60
customBrush.duration = 180
customBrush.reconcile(previous: oldBrush, at: local(15, 8))
precondition(customBrush.completed == oldBrush.completed && customBrush.armed == oldBrush.armed)
print("Time goals, scheduled evening work, weekday reports and optional guide edits passed")

var redirectLog = Journal()
let early = local(14, 23, 59)
let nextMorning = local(15, 0, 5)
redirectLog.recordReturn(to: selective, at: early, calendar: cal)
redirectLog.recordReturn(to: selective, at: nextMorning, calendar: cal)
redirectLog.recordReturn(to: interval, at: nextMorning, calendar: cal)
let daysOfReturns = redirectLog.report(now: local(15, 7), days: 7, calendar: cal)
precondition(daysOfReturns.returns == 3 && daysOfReturns.daysWithReturns == 2)
precondition(daysOfReturns.weekday(3, calendar: cal).returns == 2)
let byReturnDay = daysOfReturns.bins(days: 7, calendar: cal).map(\.report.returns)
precondition(byReturnDay == [0, 0, 0, 0, 0, 1, 2])
let oneHabit = redirectLog.report(now: local(15, 7), days: 1, habitID: selective.id, calendar: cal)
precondition(oneHabit.returns == 1 && oneHabit.daysWithReturns == 1)

let eight = annualLog.report(now: local(23), days: 8, calendar: cal)
let dailyColumns = eight.bins(days: 0, calendar: cal)
precondition(
    dailyColumns.count == 8 && dailyColumns.allSatisfy { $0.id == $0.lastDay && $0.report.finished.count == 1 })
for days in [7, 30, 90, 0] {
    let sample = annualLog.report(now: last, days: days == 0 ? nil : days, calendar: cal)
    let columns = sample.bins(days: days, calendar: cal)
    precondition(columns.flatMap(\.report.visits) == sample.visits)
    precondition(columns.last?.lastDay == LocalDay.key(last, in: cal))
    for (previous, next) in zip(columns, columns.dropFirst()) {
        precondition(cal.date(byAdding: .day, value: 1, to: previous.end) == next.start)
    }
}
precondition(split.bins(days: 7, calendar: cal).last?.report.typicalDelay == 31)
precondition(split.bins(days: 7, calendar: cal).dropLast().last?.report.typicalDelay == 20)
print("Daily redirects, filtered totals, 8-day history, timing and date ranges across DST passed")

func localDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    cal.date(from: .init(year: year, month: month, day: day, hour: hour, minute: minute))!
}
// If a custom time falls into the spring gap, start at the next valid minute.
// During the repeated fall hour a single check-in must cover both occurrences.
var changing = Habit(title: "Early start", hour: 2, minute: 30, proof: .manual)
let spring = localDate(2027, 3, 14, 3, 0)
precondition(changing.next(spring.addingTimeInterval(-1), calendar: cal) == spring)
precondition(changing.start(spring, calendar: cal) == spring)
precondition(changing.next(spring, calendar: cal) == localDate(2027, 3, 15, 2, 30))
changing.hour = 1
let firstOneThirty = localDate(2027, 11, 7, 0, 0).addingTimeInterval(90 * 60)
let secondOneThirty = firstOneThirty.addingTimeInterval(3600)
changing.completed = firstOneThirty
precondition(changing.start(secondOneThirty, calendar: cal) == firstOneThirty)
precondition(changing.done(secondOneThirty, calendar: cal))
precondition(changing.next(secondOneThirty, calendar: cal) == localDate(2027, 11, 8, 1, 30))

var yearEnd = Habit(title: "End of day", hour: 23, minute: 59, proof: .timer, duration: 120)
let lastMinute = localDate(2027, 12, 31, 23, 59)
let newYear = localDate(2028, 1, 1, 0, 1)
yearEnd.armed = lastMinute
yearEnd.completed = newYear
var newYearLog = Journal()
newYearLog.sync([yearEnd], at: newYear, calendar: cal)
let crossYear = newYearLog.report(now: newYear, days: 7, calendar: cal)
precondition(crossYear.finished.first?.day == 20_271_231)
precondition(crossYear.typicalDelay == 2 && crossYear.seconds == 120)
precondition(crossYear.bins(days: 7, calendar: cal).dropLast().last?.report.finished.count == 1)
precondition(crossYear.bins(days: 7, calendar: cal).last?.report.visits.isEmpty == true)
precondition(yearEnd.next(localDate(2028, 2, 28, 23, 59), calendar: cal) == localDate(2028, 2, 29, 23, 59))
print("Custom times in missing and repeated hours, New Year and leap day passed")

// A walk, its first-stop receipt and the finish all belong to one scheduled day.
do {
    // MorningPlan uses the device's local clock. Keep these timestamps local as
    // well, independently of the fixed New York fixtures in the DST tests.
    func local(_ day: Int, _ hour: Int = 6, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: .init(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    var task = Habit.brushing
    task.armed = local(16)
    var plan = MorningPlan(for: task)
    let begin = local(16, 6, 2)
    let hit = local(16, 6, 10)
    let finish = local(16, 6, 14)
    let tomorrow = local(17)
    precondition(MorningPlan.suggested(in: [task])?.method == .direct)
    precondition(plan.ready && !plan.alarm && plan.followUp == 0)
    let direct = MorningTrace(plan: plan, arrival: nil, habit: task, finished: finish)!
    precondition(direct.first == finish && direct.kind == .direct && direct.followDate == nil)
    plan.method = .walk
    plan.followUp = 10
    precondition(plan.checkpoint(habit: task, evidence: .steps(14), began: begin, at: hit) == nil)
    precondition(plan.checkpoint(habit: task, evidence: .away(20), began: begin, at: hit) == nil)
    precondition(plan.checkpoint(habit: task, evidence: .steps(15), began: begin, at: tomorrow) == nil)
    precondition(plan.checkpoint(habit: task, evidence: .steps(15), began: local(16, 5, 59), at: hit) == nil)
    precondition(plan.checkpoint(habit: task, evidence: .steps(15), began: finish, at: hit) == nil)
    let walked = plan.checkpoint(habit: task, evidence: .steps(15), began: begin, at: hit)!
    precondition(walked.applies(to: plan, habit: task, at: finish))
    precondition(!walked.applies(to: plan, habit: task, at: tomorrow))
    precondition(!walked.applies(to: plan, habit: Habit.brushing, at: finish))
    let encoded = try JSONEncoder().encode(walked)
    let receipt = try JSONDecoder().decode(MorningArrival.self, from: encoded)
    precondition(receipt == walked && receipt.applies(to: plan, habit: task, at: finish))
    plan.steps = 25
    precondition(!walked.applies(to: plan, habit: task, at: finish))
    plan.steps = 15
    let trace = MorningTrace(plan: plan, arrival: walked, habit: task, finished: finish)!
    precondition(trace.first == hit && trace.followDate == local(16, 6, 24))
    precondition(MorningTrace(plan: plan, arrival: nil, habit: task, finished: finish) == nil)
    precondition(MorningTrace(plan: plan, arrival: walked, habit: task, finished: tomorrow) == nil)
    precondition(
        MorningTrace(plan: plan, arrival: walked, habit: task, finished: local(17, 5, 57))?.followDate == nil)
    var log = Journal()
    log.record(task, at: finish, seconds: 120, morning: trace)
    let key = log.visits[0].id
    precondition(!log.answerMorning(.up, for: key, at: local(16, 6, 23)))
    precondition(!log.answerMorning(.up, for: key, at: tomorrow))
    precondition(log.answerMorning(.up, for: key, at: local(16, 6, 24)))
    precondition(!log.answerMorning(.back, for: key, at: local(16, 6, 25)))
    plan.method = .scan
    precondition(!plan.ready && !plan.accepts(.code("000")))
    let raw = "https://example.invalid/not-a-link-to-open?demo"
    precondition(PairedMarker(payload: "") == nil)
    let marker = PairedMarker(payload: raw)!
    precondition(marker != PairedMarker(payload: raw)!)
    precondition(marker.matches(raw) && !marker.matches(raw + " ") && !marker.matches(""))
    plan.marker = marker
    let persisted = try JSONEncoder().encode(plan)
    precondition(!String(decoding: persisted, as: UTF8.self).contains("example.invalid"))
    plan = try JSONDecoder().decode(MorningPlan.self, from: persisted)
    precondition(plan.accepts(.code(raw)) && !plan.accepts(.steps(200)) && !plan.accepts(.away(19)))
    let scan = plan.checkpoint(habit: task, evidence: .code(raw), began: begin, at: hit)!
    precondition(!scan.travel && scan.applies(to: plan, habit: task, at: finish))
    let away = plan.checkpoint(habit: task, evidence: .away(20), began: tomorrow, at: local(17, 6, 20))!
    let t = MorningTrace(plan: plan, arrival: away, habit: task, finished: local(17, 6, 25))!
    precondition(t.travel && t.kind == .walk)
    log.record(task, at: local(17, 6, 25), seconds: 0, morning: t)
    precondition(log.answerMorning(.back, for: log.visits.last!.id, at: local(17, 6, 50)))
    let summary = MorningSummary(visits: log.visits)
    precondition(summary.total == 2 && summary.medianMinutes == 15 && summary.withinGoal == 1)
    precondition(summary.returned == 1 && summary.confirmedUp == 1 && summary.daysWithMovement == 2)
    let output = log.report(now: local(17, 7)).csv
    precondition(
        output.contains("Stayed up") && output.contains("Went back to bed") && !output.contains("example.invalid"))
    plan.marker = PairedMarker(payload: "replacement")
    precondition(!scan.applies(to: plan, habit: task, at: finish))
    task.completed = finish
    precondition(plan.checkpoint(habit: task, evidence: .away(22), began: begin, at: finish) == nil)
    print(
        "Morning steps, paired scans, private storage, rehearsal boundaries, travel, reset, timing and self-reports passed"
    )
}

do {
    let start = local(16)
    func event(_ app: TrackedApp, _ kind: AppEvent.Kind, _ sec: Int) -> AppEvent {
        .init(app, kind, at: start.addingTimeInterval(Double(sec)))
    }
    let feed: [AppEvent] = [
        event(.instagram, .redirected, 0),
        event(.instagram, .redirected, 1),
        event(.instagram, .closed, 2),
        event(.tiktok, .opened, 60),
        event(.tiktok, .opened, 61),
        event(.tiktok, .closed, 180),
        event(.tiktok, .closed, 181),
        event(.youtube, .opened, 210),
        event(.instagram, .opened, 300),
        event(.youtube, .closed, 302),
        event(.instagram, .closed, 360),
        event(.youtube, .opened, 700),
        event(.youtube, .closed, 16_000),
        event(.instagram, .opened, 17_000),
        event(.instagram, .pause, 17_001),
        event(.instagram, .closed, 17_120),
        event(.youtube, .opened, 18_000),
        event(.tiktok, .opened, 19_000),
        event(.tiktok, .closed, 19_060),
        event(.youtube, .opened, 90_000),
    ]
    let now = local(16, 12)
    let report = AppReport(feed.reversed(), through: now, days: 1, calendar: cal)
    precondition(report.totalOpens == 8 && report.attempts == 1 && report.estimated == 240)
    precondition(report.unpaired == 4 && report.completedPairs == 3 && report.average == 80)
    precondition(report.rows[0].opens == 3 && report.rows[0].estimated == 60)
    precondition(report.rows[1].opens == 2 && report.rows[1].estimated == 180)
    precondition(report.rows[2].opens == 3 && report.rows[2].estimated == nil)
    precondition(report.mostOpened == [.instagram, .youtube] && report.busiest == [6])
    precondition(report.firstByMorning == [feed[0]])
    precondition(report.entries.count == 8 && report.entries.filter { $0.tooLong }.count == 1)
    precondition(report.entries.compactMap(\.duration).reduce(0, +) == 240)
    precondition(report.morningOrder(in: [], calendar: cal).observed == 0)
    let task = Habit.brushing
    let finish = local(16, 6, 15)
    var v = Visit(task, at: finish, completion: finish, calendar: cal)
    v.morning = MorningTrace(plan: MorningPlan(for: task), arrival: nil, habit: task, finished: finish)
    let order = report.morningOrder(in: [v], calendar: cal)
    precondition(order.observed == 1 && order.finishedFirst == 0)
    let later = AppReport([event(.youtube, .opened, 1800)], through: now, days: 1, calendar: cal)
    precondition(later.morningOrder(in: [v], calendar: cal).finishedFirst == 1)
    let noClose = AppReport([feed[3]], through: now, days: 1, calendar: cal)
    precondition(noClose.average == nil && noClose.estimated == nil && noClose.unpaired == 1)
    let overnight: [AppEvent] = [
        .init(.instagram, .opened, at: local(15, 23, 56)),
        .init(.instagram, .closed, at: local(16, 0, 6)),
    ]
    let today = AppReport(overnight, through: now, days: 1, calendar: cal)
    precondition(today.totalOpens == 0 && today.average == 600 && today.estimated == 360)
    precondition(AppReport(overnight, through: now, days: 2, calendar: cal).estimated == 600)
    let repeated: [AppEvent] = [
        .init(.youtube, .opened, at: firstOneThirty), .init(.youtube, .closed, at: secondOneThirty),
    ]
    precondition(AppReport(repeated, through: secondOneThirty, days: 1, calendar: cal).estimated == 3600)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let ledger = AppLedger(root: root)
    let initial = try ledger.events(now: now)
    precondition(initial.isEmpty && !FileManager.default.fileExists(atPath: ledger.url.path))
    try ledger.append(.init(.youtube, .opened, at: cal.date(byAdding: .day, value: -36, to: now)!))
    for e in feed.dropLast() { try ledger.append(e) }
    let fresh = try AppLedger(root: root).events(now: now)
    precondition(fresh == Array(feed.dropLast()))
    let periods = AppPeriods(
        fresh + overnight + [
            .init(.youtube, .opened, at: local(9, 11, 45)),
            .init(.youtube, .closed, at: local(9, 11, 46)),
            .init(.tiktok, .opened, at: local(9, 12, 1)),
        ], through: now, calendar: cal)
    precondition(periods[1].totalOpens == 8 && periods[1].estimated == 600)
    precondition(periods[7].totalOpens == 9 && periods[7].estimated == 840)
    precondition(periods[30].totalOpens == 11 && periods[30].estimated == 900)
    precondition(periods.previous.totalOpens == 1 && periods.previous.estimated == 60)
    print("Cached ranges, overnight attribution and same-time weekly comparison passed")
    let history = AppReport(fresh, through: now, days: 1, calendar: cal)
    precondition(history.totalOpens == report.totalOpens && history.estimated == report.estimated)
    try ledger.clear(now: now)
    let empty = try ledger.events(now: now)
    precondition(empty.isEmpty && AppReport(empty, through: now, days: 30).estimated == nil)
    print(
        "App activity ledger, duplicate and lost events, interrupted sessions, redirects, midnight, DST, exclusions, retention and erase passed"
    )
}

// The independent accounting ledger works across process restarts and uses
// the same budget for anonymous or per-app Shortcuts signals.
do {
    let suite = UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let wake = Habit.bathroomMirror.boundary(Date())
    func t(_ seconds: Double) -> Date { wake.addingTimeInterval(seconds) }
    var journal = Habit.whoopJournal
    var mirror = Habit.bathroomMirror
    mirror.armed = t(-86400)
    journal.armed = mirror.armed
    var list = [mirror, journal]
    var m = WakeUsage()
    var paused = [journal, mirror]
    paused[0].active = false
    for i in paused.indices { paused[i].block = false }
    let activated = Routine.enableSharedMorning(paused, at: t(20))
    precondition(activated.map(\.id) == paused.map(\.id))
    precondition(activated.allSatisfy { $0.active && $0.block && $0.armed == wake })
    precondition(m.status(activated, at: t(21))?.seconds == 300)
    precondition(Routine.enableSharedMorning([journal], at: wake) == [journal])
    let custom = paused + [.brushing]
    precondition(Routine.enableSharedMorning(custom, at: wake) == custom)
    prefs.set(true, forKey: Routine.journalVersion)
    try Routine.save(activated, to: prefs)
    precondition(Routine.load(from: prefs, at: t(22)) == activated)
    try Routine.save(paused, to: prefs)
    precondition(Routine.load(from: prefs, at: t(23)) == paused)
    precondition(m.receive(.opened(.instagram), list: list, at: t(-40)) == nil)
    precondition(m.status(list, at: t(-1)) == nil)
    precondition(m.receive(.closed(.instagram), list: list, at: t(10)) == nil)
    precondition(m.status(list, at: t(100))?.seconds == 300)
    precondition(m.receive(.opened(.youtube), list: list, at: t(101)) == nil)
    precondition(m.receive(.opened(.instagram), list: list, at: t(110)) == nil)
    m.receive(.opened(.instagram), list: list, at: t(113))
    m.receive(.closed(.instagram), list: list, at: t(180))
    precondition(m.status(list, at: t(400))?.seconds == 230)
    m.save(prefs)
    m = WakeUsage.read(prefs)
    m.receive(.opened(.tiktok), list: list, at: t(410))
    m.receive(.opened(.instagram), list: list, at: t(480))
    m.receive(.closed(.tiktok), list: list, at: t(481))
    m.save(prefs)
    m = WakeUsage.read(prefs)
    precondition(m.status(list, at: t(500))?.seconds == 140)
    precondition(m.required(in: list, at: t(639.99)) == nil)
    precondition(m.receive(.opened(.tiktok), list: list, at: t(640)) == journal)
    precondition(m.status(list, at: t(644))?.seconds == 0)
    precondition(m.receive(.opened(nil), list: list, at: t(650)) == journal)
    journal.completed = t(700)
    list = [mirror, journal]
    precondition(m.status(list, at: t(1000))?.seconds == 120)
    m.receive(.opened(.tiktok), list: list, at: t(1000))
    m.receive(.closed(.tiktok), list: list, at: t(1063))
    m.save(prefs)
    m = WakeUsage.read(prefs)
    precondition(m.status(list, at: t(2000))?.seconds == 57)
    m.receive(.opened(nil), list: list, at: t(2010))
    precondition(m.receive(.opened(.instagram), list: list, at: t(2066.99)) == nil)
    precondition(m.receive(.opened(.tiktok), list: list, at: t(2067)) == mirror)
    precondition(m.required(in: list, at: t(2088)) == mirror)
    mirror.completed = t(2100)
    list = [mirror, journal]
    precondition(m.receive(.opened(.instagram), list: list, at: t(2110)) == nil && m.status(list, at: t(2110)) == nil)
    let next = mirror.next(wake)
    precondition(m.status(list, at: next.addingTimeInterval(-1)) == nil)
    precondition(m.receive(.opened(nil), list: list, at: next) == nil && m.status(list, at: next)?.seconds == 300)
    m.receive(.closed(nil), list: list, at: t(2111))
    precondition(m.status(list, at: next.addingTimeInterval(60))?.seconds == 240)
    precondition(m.receive(.opened(nil), list: list, at: next.addingTimeInterval(301)) == journal)
    var early = WakeUsage()
    journal.completed = nil
    mirror.completed = nil
    list = [journal, mirror]
    early.receive(.opened(nil), list: list, at: t(1))
    early.receive(.foreground, list: list, at: t(11))
    journal.completed = t(25)
    precondition(early.status([journal,mirror], at: t(26))?.seconds == 120)
    journal.completed = nil
    precondition(early.status([journal,mirror], at: t(27))?.seconds == 290)
    print("PASS shared 300/120, both orders, late close, switches, cold restart, exact thresholds, no overrun transfer, early verification, undo, midnight and next wake")
}

do {
    let names = ["SUN","MON","TUE","WED","THU","FRI","SAT"]
    let cal = Calendar(identifier: .gregorian)
    let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 20))!
    for n in 0..<14 {
        let date = cal.date(byAdding: .day, value: n, to: start)!
        let previous = names[n % 7], today = names[(n + 1) % 7]
        precondition(Habit.matchesJournalRow(date, previous: previous, today: today, checked: true))
        precondition(!Habit.matchesJournalRow(date, previous: previous, today: today, checked: false))
        precondition(!Habit.matchesJournalRow(date, previous: today, today: previous, checked: true))
        precondition(!Habit.matchesJournalRow(date, previous: "", today: today, checked: true))
    }
    print("PASS My Journal prior weekday, Sunday rollover, New Year, empty and swapped labels")
}
