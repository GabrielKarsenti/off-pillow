#if DEBUG && targetEnvironment(simulator)
import Foundation
import AppIntents

/// Only available to an isolated simulator launch. Never ship fixture history
/// in a phone build, or write to the simulator user's normal journal.
enum TestScene {
    static let env = ProcessInfo.processInfo.environment
    static var fakeHardware: Bool { enabled && env["BRUSH_TEST_HARDWARE"] == "1" }
    static var enabled: Bool {
        env["BRUSH_TEST_SUITE"].flatMap { UUID(uuidString: $0) } != nil
    }
    static var offset: TimeInterval {
        guard let value = env["BRUSH_TEST_MINUTE"].flatMap(Int.init) else { return 0 }
        let key = "TestClock-\(value)"
        if let existing = Routine.prefs.object(forKey: key) as? Double { return existing }
        let seconds = min(59, max(0, env["BRUSH_TEST_SECOND"].flatMap(Int.init) ?? 0))
        let offset = Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(value * 60 + seconds))
            .timeIntervalSinceNow
        Routine.prefs.set(offset, forKey: key)
        return offset
    }
    static var tab: BrushTab { BrushTab(rawValue: env["BRUSH_TEST_TAB"] ?? "") ?? .today }
    static func sheet(list: [Habit]) -> Sheet? {
        switch env["BRUSH_TEST_SHEET"] {
        case "timer": return list.first.map { .timer($0.id) }
        case "new": return .edit(Habit())
        case "edit": return list.first.map { .edit($0) }
        case "sky": return .sky
        case "wake": return .wakePlan
        case "stop": return list.first.map { .checkpoint($0.id) }
        case "apps": return .activity
        case "settings": return .settings
        case "help": return .redirects
        default: return nil
        }
    }
    /// Named-event fixtures exist only in disposable simulator suites. The
    /// totals match the sample table so pairing and display can be inspected.
    static func activity(at now: Date) {
        guard enabled else { return }
        let ledger = AppLedger()
        guard (try? ledger.events(now: now).isEmpty) == true else { return }
        let d = Calendar.current.startOfDay(for: now)
        let rows: [(TrackedApp, Int, Int, Int)] = [
            (.instagram, 47, 8, 4320), (.tiktok, 23, 5, 3240), (.youtube, 12, 2, 2160),
        ]
        for n in stride(from: 14, through: 1, by: -1) {
            let base = d.addingDays(-n)
            for k in 0..<(5 + n % 7) {
                let time = base.addingTimeInterval(Double(6 * 3600 + 3100 * k + n * 60))
                let name = TrackedApp.allCases[(n + k) % 3]
                try? ledger.append(.init(name, k == 0 && n % 2 == 1 ? .redirected : .opened, at: time))
                try? ledger.append(.init(name, .closed, at: time.addingTimeInterval(k == 0 ? 12 : 190)))
            }
        }
        var returned = 0
        for (app, _, blocked, _) in rows {
            for _ in 0..<blocked {
                let date = d.addingTimeInterval(Double(6 * 3600 + 60 + returned * 43))
                try? ledger.append(.init(app, .redirected, at: date))
                try? ledger.append(.init(app, .closed, at: date.addingTimeInterval(2)))
                returned += 1
            }
        }
        var offset = 0
        for i in 0..<39 {
            for (name, opens, blocked, total) in rows where i < opens - blocked {
                let n = opens - blocked
                let date = d.addingTimeInterval(Double(7 * 3600 + offset * 660))
                let duration = total / n + (i < total % n ? 1 : 0)
                try? ledger.append(.init(name, .opened, at: date))
                try? ledger.append(.init(name, .closed, at: date.addingTimeInterval(Double(duration))))
                offset += 1
            }
        }
    }
    @MainActor static func make(at now: Date) -> ([Habit], Journal)? {
        guard let scenario = env["BRUSH_TEST_DATA"] else { return nil }
        var h = Habit.brushing
        h.armed = h.boundary(now)
        var j = Journal()
        switch scenario {
        case "resume":
            return (Routine.load(at: now), j)
        case "render1", "render2", "render3", "render4", "render5", "newMirror", "legacyMirror", "mirrorReset", "mirrorDone", "contracts", "consent", "journalDone", "recapTest", "bothDone":
            let defaults = Routine.prefs
            if scenario == "legacyMirror" {
                h.hour = 8
                h.armed = h.boundary(now)
                h.completed = h.armed?.addingTimeInterval(3900)
                defaults.set(try? JSONEncoder().encode([h]), forKey: "habits")
                defaults.set(try? JSONEncoder().encode(MorningPlan(for: h)), forKey: "morningPlan")
                defaults.set(h.id.uuidString, forKey: "redirect")
            } else {
                defaults.removeObject(forKey: "habits")
            }
            defaults.removeObject(forKey: Routine.mirrorVersion)
            defaults.removeObject(forKey: Routine.journalVersion)
            var fresh = Routine.load(at: now)
            if scenario.hasPrefix("render") {
                defaults.set(Int(scenario.suffix(1)) ?? 1, forKey: "wakeLayout")
                var usage = WakeUsage()
                usage.receive(.opened(.instagram), list: fresh, at: now.addingTimeInterval(-100))
                usage.receive(.closed(.instagram), list: fresh, at: now.addingTimeInterval(-22))
                usage.save(defaults)
            }
            if scenario == "journalDone" || scenario == "bothDone" {
                fresh[1].completed = now.addingTimeInterval(-20)
                if scenario == "bothDone" { fresh[0].completed = now.addingTimeInterval(-5) }
                try? Routine.save(fresh)
            }
            if scenario == "mirrorReset" {
                for i in fresh.indices {
                    fresh[i].armed = Calendar.current.date(byAdding: .day, value: -1, to: fresh[i].boundary(now))
                }
                try? Routine.save(fresh)
            } else if scenario == "mirrorDone" {
                fresh[0].armed = fresh[0].start(now)
                fresh[0].completed = fresh[0].start(now).addingTimeInterval(3600)
                try? Routine.save(fresh)
            }
            return (fresh, j)
        case "walk", "scan", "reached", "manualWalk", "manualScan", "followed", "reminderOpen":
            if scenario.hasPrefix("manual") { h.proof = .manual }
            var plan = MorningPlan(for: h)
            plan.method = scenario.lowercased().contains("scan") ? .scan : .walk
            if plan.method == .scan { plan.marker = .init(payload: "fixture-marker") }
            plan.followUp = 10
            Routine.prefs.set(try? JSONEncoder().encode(plan), forKey: "morningPlan")
            let arrival = MorningArrival(
                plan: plan, start: h.start(now), time: min(now, h.start(now).addingTimeInterval(300)), travel: false
            )
            if scenario == "reached" || scenario == "followed" {
                Routine.prefs.set(try? JSONEncoder().encode(arrival), forKey: "morningArrival")
            }
            if scenario == "followed" || scenario == "reminderOpen" {
                let finish = min(now, h.start(now).addingTimeInterval(540))
                h.completed = finish
                j.record(
                    h, at: finish, seconds: 120,
                    morning: MorningTrace(plan: plan, arrival: arrival, habit: h, finished: finish))
                if scenario == "reminderOpen" {
                    let wake = BrushStore.alerts(
                        for: [h], at: finish, wake: plan, ringing: h.id, follow: j.visits.last)
                    ReminderRoute.pending = wake.first.flatMap(ReminderRoute.init)
                    var water = Habit(
                        title: "Another task", symbol: "drop.fill", hour: 5, proof: .manual, block: true)
                    water.armed = water.start(now)
                    return ([water, h], j)
                }
            }
            return ([h], j)
        case "overnight":
            h.armed = h.start(now)
            h.completed = h.start(now).addingTimeInterval(3600)
            return ([h], j)
        case "live":
            h.armed = h.start(now)
            return ([h], j)
        case "redirect":
            Routine.prefs.set(h.id.uuidString, forKey: "redirect")
            let water = Habit(title: "Optional", symbol: "drop.fill", hour: 5, proof: .manual, block: false)
            return ([water, h], j)
        case "empty": return ([], j)
        case "long":
            h.title = "Water all the plants on the balcony and check the kitchen windowsill"
            h.evidence =
                "Take a clear photo of the water level in the pot. Include all the planters, the watering can and the surrounding area in the photo."
            h.symbol = "leaf.fill"
            h.color = 2
            return ([h], j)
        case "timer":
            h.started = now.addingTimeInterval(-47)
            return ([h], j)
        case "short":
            h.proof = .timer
            h.duration = 4
            return ([h], j)
        case "activity":
            activity(at: now)
            fallthrough
        case "done":
            h.completed = min(h.boundary(now).addingTimeInterval(19993), now)
            return ([h], j)
        case "history", "many":
            var items = [
                h,
                Habit(title: "Drink water", symbol: "drop.fill", color: 3, hour: 8, proof: .manual, block: false),
                Habit(
                    title: "Go for a run", symbol: "figure.run", color: 1, hour: 15, days: [2, 4, 6], proof: .timer,
                    duration: 1500),
                Habit(
                    title: "Read", symbol: "book.fill", color: 2, hour: 21, proof: .timer, duration: 1200,
                    block: false),
            ]
            for i in items.indices { items[i].armed = items[i].boundary(now.addingDays(-90)) }
            items[0].goalMinutes = 45
            for offset in (-89)...0 {
                let date = now.addingDays(offset)
                let end = min(now, Calendar.current.startOfDay(for: date).addingDays(1).addingTimeInterval(-1))
                j.sync(items, at: Calendar.current.startOfDay(for: date).addingTimeInterval(6 * 3600))
                for i in items.indices {
                    let habit = items[i]
                    let time = habit.boundary(date).addingTimeInterval(
                        Double(8 + abs(offset * 19 + 7 * i) % 54) * 60)
                    guard time <= end, habit.due(time) else { continue }
                    if offset < -4 && abs(offset * 7 + i) % 11 < 2 { continue }
                    if offset == 0 && scenario == "many" && i == 0 { continue }
                    items[i].completed = time
                    var morning: MorningTrace?
                    if i == 0 {
                        var p = MorningPlan(for: habit)
                        p.method = .walk
                        p.followUp = 10
                        let a = MorningArrival(
                            plan: p, start: habit.start(time), time: time.addingTimeInterval(-360), travel: false)
                        morning = MorningTrace(plan: p, arrival: a, habit: habit, finished: time)
                        if let when = morning?.followDate, when <= now && offset % 4 != 0 {
                            morning?.answer = offset % 6 == 1 || offset == -3 ? .back : .up
                            morning?.answeredAt = when
                        }
                    }
                    j.record(habit, at: time, seconds: habit.isTimer ? habit.duration : 0, morning: morning)
                    if (offset + i) % 3 == 0 { j.recordReturn(to: habit, at: time) }
                }
                j.sync(items, at: end)
            }
            return (items, j)
        default: return ([h], j)
        }
    }
}
#endif

#if DEBUG && targetEnvironment(simulator) && !SCREEN_TIME
import AlarmKit
import AppIntents
import UserNotifications

extension TestScene {
    /// No system triggers are created here. Calls the action bodies in the
    /// app process, in an isolated suite, without asking for any permissions.
    @MainActor static func checkContracts() async throws {
        guard enabled, env["BRUSH_TEST_DATA"] == "contracts" else { return }
        func expect(_ ok: Bool, _ text: String) throws {
            if !ok { throw NSError(domain: "AppActionCheck", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
        }
        let now = Date()
        let ledger = AppLedger()
        try ledger.clear(now: now)
        let p = Routine.prefs
        let old = p.data(forKey: "habits")
        defer {
            p.set(old, forKey: "habits")
            p.removeObject(forKey: "pauseAppInsights")
            p.removeObject(forKey: "redirect")
            try? ledger.clear(now: .now)
        }
        var task = Habit.brushing
        task.armed = task.start(now)
        let route = MorningPlan(for: task)
        let req = BrushStore.alerts(for: [task], at: now, wake: route)
        let calendar = req.first?.trigger as? UNCalendarNotificationTrigger
        try expect(
            req.count == 1 && calendar?.repeats == true && calendar?.dateComponents.hour == 6
                && calendar?.dateComponents.minute == 0 && calendar?.dateComponents.weekday == nil, "6 AM reminder")
        try expect(req.first.flatMap(ReminderRoute.init)?.habit == task.id, "Reminder routed to wrong routine")
        try expect(
            BrushStore.alerts(for: [task], at: now, wake: route, ringing: task.id).isEmpty, "Duplicate ringing")
        guard case .relative(let daily) = WakeAlarm.schedule(for: task),
            case .weekly(let week) = daily.repeats
        else {
            try expect(false, "Weekly schedule")
            return
        }
        try expect(
            daily.time.hour == 6 && daily.time.minute == 0 && Set(week).count == 7, "Wrong alarm time or days")
        var alternate = task
        alternate.hour = 8
        alternate.minute = 47
        alternate.days = [1, 3, 7]
        guard case .relative(let custom) = WakeAlarm.schedule(for: alternate),
            case .weekly(let some) = custom.repeats
        else {
            try expect(false, "Custom schedule")
            return
        }
        try expect(
            custom.time.hour == 8 && custom.time.minute == 47 && Set(some) == [.sunday, .tuesday, .saturday],
            "Custom weekday mismatch")
        var other = route
        other.followUp = 5
        let sample = task.start(now).addingTimeInterval(60)
        let trace = MorningTrace(plan: other, arrival: nil, habit: task, finished: sample)
        var visit = Visit(task, at: sample, completion: sample)
        visit.morning = trace
        let follow = BrushStore.alerts(for: [task], at: sample, wake: other, ringing: task.id, follow: visit)
        try expect(
            follow.count == 1 && follow.first?.identifier == "morning.followUp"
                && follow.first?.content.sound == nil, "Follow-up sound or time")
        try expect(follow.first.flatMap(ReminderRoute.init)?.visit == visit.id, "Follow-up lost its morning")
        visit.morning?.answer = .up
        try expect(
            BrushStore.alerts(for: [task], at: sample, wake: other, ringing: task.id, follow: visit).isEmpty,
            "Already answered")
        do {
            try await RoutineRedirect.request(task) { throw CancellationError() }
            try expect(false, "Foreground cancellation was ignored")
        } catch is CancellationError {}
        try expect(p.string(forKey: "redirect") == nil, "Stale redirect after a cancelled switch")
        let pending = AppSignals.opening(.instagram, at: now, list: [task])
        try expect(pending?.id == task.id, "Missed pending routine")
        let stop = RecordFeedClose()
        stop.feed = .instagram
        _ = try await stop.perform()
        // A permitted switch must silently exit before asking for a foreground transition.
        task.completed = now
        try Routine.save([task])
        _ = try await CheckBrushRoutines().perform()
        for choice in [FeedChoice.tiktok, .youtube] {
            let open = RecordFeedOpen()
            open.feed = choice
            _ = try await open.perform()
            try await Task.sleep(for: .milliseconds(30))
            let close = RecordFeedClose()
            close.feed = choice
            _ = try await close.perform()
        }
        try expect(p.string(forKey: "redirect") == nil, "Unexpected foreground request")
        let recorded = try ledger.events(now: .now)
        try expect(
            recorded.map(\.kind) == [.redirected, .closed, .opened, .closed, .opened, .closed], "Event sequence")
        try expect(
            recorded.map(\.app) == [.instagram, .instagram, .tiktok, .tiktok, .youtube, .youtube],
            "Named input mismatch")
        let stats = AppReport(recorded, through: .now, days: 2)
        try expect(
            stats.attempts == 1 && stats.completedPairs == 2 && stats.totalOpens == 3, "Incorrect duration pairing")
        let reader = ActivityReader()
        let cached = try await reader.read(through: .now, ledger: ledger)
        try expect(
            cached.week.totalOpens == stats.totalOpens && cached.week.attempts == stats.attempts,
            "Background snapshot changed the totals")
        p.set(true, forKey: "pauseAppInsights")
        var mirror = Habit.bathroomMirror
        let wake = mirror.boundary(now)
        mirror.armed = Calendar.current.date(byAdding: .day, value: -1, to: wake)
        try expect(
            BrushStore.alerts(for: [mirror], at: now, wake: .init(for: mirror)).isEmpty,
            "A silent mirror plan scheduled a reminder")
        var journal = Habit.whoopJournal
        journal.armed = mirror.armed
        try expect(AppSignals.opening(.youtube, at: wake, list: [mirror, journal]) == nil, "YouTube should be free")
        for app in [TrackedApp.instagram, .tiktok] {
            try expect(AppSignals.opening(app, at: wake.addingTimeInterval(-1), list: [mirror, journal]) == nil,
                "Pre-alarm access failed")
            try expect(AppSignals.opening(app, at: wake, list: [mirror]) == mirror, "Mirror redirect missing")
            try expect(AppSignals.opening(app, at: wake, list: [journal]) == journal, "WHOOP redirect missing")
        }
        for reflection in [false, true] {
            for bathroom in [false, true] {
                for live in [false, true] {
                    let result = MirrorEvidence(
                        reflectionWithPhone: reflection, bathroom: bathroom, liveScene: live)
                    try expect(result.accepted == (reflection && bathroom && live), "Mirror acceptance criteria")
                }
            }
        }
        mirror.completed = wake
        try Routine.save([mirror])
        _ = try await CheckBrushRoutines().perform()
        try expect(p.string(forKey: "redirect") == nil, "Mirror check redirected after completion")
        for app in [TrackedApp.instagram, .tiktok] {
            try expect(AppSignals.opening(app, at: wake, list: [mirror]) == nil, "App still redirects after photo")
            try expect(
                AppSignals.opening(app, at: mirror.next(wake), list: [mirror]) == mirror, "Next morning missed")
        }
        task.completed = nil
        try expect(
            AppSignals.opening(.youtube, at: .now, list: [task])?.id == task.id, "Pause bypassed the routine")
        _ = try await stop.perform()
        let afterPause = try ledger.events(now: .now)
        try expect(afterPause == recorded, "Paused capture wrote data")
        try ledger.clear(now: .now)
        let cleared = try await reader.read(through: .now, ledger: ledger)
        try expect(cleared.month.earliest == nil && cleared.week.totalOpens == 0, "Erased history reappeared")
        let store = BrushStore.shared
        guard let primary = store.wakeHabit, primary.isBathroomMirror else {
            try expect(false, "No mirror schedule")
            return
        }
        let bad = VerifyWHOOPJournal()
        bad.screenshot = IntentFile(data: Data([1, 2, 3]), filename: "invalid.png", type: .png)
        do {
            _ = try await bad.perform()
            try expect(false, "Invalid evidence was accepted")
        } catch JournalCheckError.unreadable {}
        try expect(store.allowance?.stage == .journal && !store.checking, "Invalid evidence advanced the phase")
        var checks = store.list
        for i in checks.indices {
            checks[i].hour = 0
            checks[i].minute = 0
            checks[i].armed = checks[i].boundary(now)
            checks[i].completed = nil
        }
        try Routine.save(checks)
        WakeUsage().save(p)
        _ = try await CheckBrushRoutines().perform()
        try expect(WakeUsage.read().status(checks, at: Date())?.running == true, "Open action missed")
        _ = try await PauseWakeAllowance().perform()
        let paused = WakeUsage.read().status(checks, at: Date())
        try expect(paused?.stage == .journal && paused?.running == false && WakeUsage.read().sawClose, "Close missed")
        let openTap = RecordFeedOpen()
        openTap.feed = .tiktok
        _ = try await openTap.perform()
        let stopTap = RecordFeedClose()
        stopTap.feed = .tiktok
        _ = try await stopTap.perform()
        let closed = WakeUsage.read()
        try expect(closed.beforeJournal > 0 && closed.status(checks, at: Date())?.running == false, "Named close missed")
        try Routine.save(store.list)
        var later = primary
        later.hour = 8
        later.minute = 45
        try store.save(later, replacing: primary)
        let saved = Routine.load(from: p, at: store.clock)
        let newStart = later.boundary(store.clock)
        try expect(saved.count == 2 && saved.allSatisfy { $0.minutes == 525 }, "Wake time did not move together")
        try expect(Routine.required(in: saved, at: wake) == nil, "Former alarm time redirected")
        try expect(saved.allSatisfy { $0.blocks(newStart) }, "Rescheduled checks did not start together")
    }
}
#endif
