import AVFoundation
import SwiftUI
import UserNotifications

#if SCREEN_TIME
import FamilyControls
#endif

enum BrushTab: String, CaseIterable {
    case today = "Today"
    case plan = "Routines"
    case stats = "Stats"
    case history = "History"

    var label: String { self == .today ? "Wake" : self == .plan ? "Plan" : rawValue }
    var icon: String {
        switch self {
        case .today: "sunrise.fill"
        case .plan: "list.bullet.below.rectangle"
        case .stats: "chart.bar.fill"
        case .history: "calendar"
        }
    }
}

enum Sheet: Identifiable {
    case recap
    case edit(Habit)
    case wakePlan
    case checkpoint(UUID)
    case whoop(UUID)
    case settings, sky, redirects, activity
    case timer(UUID)
    case note(Visit)
    case explain
    var id: String {
        switch self {
        case .recap: "recap"
        case .wakePlan: "wakePlan"
        case .checkpoint(let id): "checkpoint-\(id)"
        case .whoop(let id): "whoop-\(id)"
        case .edit(let h): "edit-\(h.id)"
        case .settings: "settings"
        case .sky: "sky"
        case .redirects: "redirects"
        case .activity: "activity"
        case .timer(let id): "timer-\(id)"
        case .note(let v): "note-\(v.id)"
        case .explain: "explain"
        }
    }
}

@Observable @MainActor
final class BrushStore {
    // The in-process shortcut and the Wake tab must commit through one store.
    static let shared = BrushStore()
    private(set) var list: [Habit]
    private(set) var usage = WakeUsage.read()
    var allowance: WakeUsage.Status? { usage.status(list, at: now) }
    var wakePair: (journal: Habit, mirror: Habit)? { WakeUsage.pair(list, at: now) }
    var bathroomChecks: (journal: Habit, mirror: Habit)? {
        guard let journal = list.first(where: { $0.active && $0.proof == .whoop && $0.block }),
              let mirror = list.first(where: { $0.active && $0.isBathroomMirror && $0.block }) else { return nil }
        return (journal, mirror)
    }
    var bathroomFlow: Bool { bathroomChecks != nil }
    var showingWake: Bool {
        guard let pair = bathroomChecks, let focus, focus.id == pair.journal.id || focus.id == pair.mirror.id else {
            return false
        }
        guard let current = WakeUsage.next(list, at: now) else { return true }
        return !needsFirstStop(current, at: now)
    }
    func pauseUsage(at time: Date) {
        WakeUsage.handle(.foreground, list: list, at: time)
        usage = WakeUsage.read()
    }
    private(set) var journal = Journal()
    private(set) var now: Date
    var tab: BrushTab = .today
    var selected: UUID?
    var pickedDay: Date
    var filterID: UUID?
    var sheet: Sheet?
    var camera: Habit?
    var retake: Habit?
    var checking = false
    var message = ""
    var historyError: String?
    var alertStatus: UNAuthorizationStatus = .notDetermined
    var denied: Bool { alertStatus == .denied && list.contains { $0.active && $0.notify } }
    var finishedID: UUID?
    var confirmUndo: Habit?
    var plannedMorning: MorningPlan?
    var arrival: MorningArrival?
    var alarmIsSet = false
    var alarmProblem: String?
    var changingAlarm = false
    #if BRUSH_LIVE
    var liveEnabled = Routine.prefs.bool(forKey: "liveTimers")
    var liveIssue: String?
    var liveIDs = Set<UUID>()
    @ObservationIgnored private var live = LiveTimers()
    func updateLiveTimers(starting id: UUID? = nil) {
        let enabled = liveEnabled
        live.refresh(list, at: clock, enabled: enabled, start: id) { [weak self] ids, issue in
            guard let self, self.liveEnabled == enabled else { return }
            self.liveIDs = ids
            self.liveIssue = issue
        }
    }
    #endif
    @ObservationIgnored private var opened = Date()
    @ObservationIgnored private let file = JournalFile()
    @ObservationIgnored private var canWrite = true
    @ObservationIgnored private var reminders: Task<Void, Never>?
    @ObservationIgnored private var calendar = Calendar.current
    @ObservationIgnored private var clockOffset: TimeInterval = 0
    #if SCREEN_TIME
    var picking = false
    var selection = Gate.allowed
    var enabled = Gate.enabled
    #endif

    var clock: Date { Date().addingTimeInterval(clockOffset) }

    init() {
        let launchDate = Date()
        var initial = Routine.load(at: launchDate)
        if CommandLine.arguments.contains("--enable-shared-morning") {
            let enabled = Routine.enableSharedMorning(initial, at: launchDate)
            if enabled != initial, (try? Routine.save(enabled)) != nil { initial = enabled }
        }
        list = initial
        plannedMorning = Routine.prefs.data(forKey: "morningPlan").flatMap {
            try? JSONDecoder().decode(MorningPlan.self, from: $0)
        }
        arrival = Routine.prefs.data(forKey: "morningArrival").flatMap {
            try? JSONDecoder().decode(MorningArrival.self, from: $0)
        }
        now = launchDate
        pickedDay = launchDate
        do { journal = try file.read() } catch {
            // Don't replace a previously written journal if the file is unreadable.
            canWrite = false
            historyError = "Couldn’t load your history. Your saved file is untouched. Try reopening Off Pillow."
        }
        #if DEBUG && targetEnvironment(simulator)
        if TestScene.enabled {
            clockOffset = TestScene.offset
            now = clock
            pickedDay = now
            if let scene = TestScene.make(at: now) {
                list = scene.0
                journal = scene.1
                plannedMorning = Routine.prefs.data(forKey: "morningPlan").flatMap {
                    try? JSONDecoder().decode(MorningPlan.self, from: $0)
                }
                arrival = Routine.prefs.data(forKey: "morningArrival").flatMap {
                    try? JSONDecoder().decode(MorningArrival.self, from: $0)
                }
            }
            tab = TestScene.tab
            sheet = TestScene.sheet(list: list)
        }
        #endif
        if let data = Routine.prefs.data(forKey: Routine.previousMorning),
            let previous = try? JSONDecoder().decode([Habit].self, from: data)
        {
            // Fill any history gap against the *old* plan, never the new one.
            journal.sync(previous, at: now)
        }
        journal.sync(list, at: now)
        saveJournal()
    }

    var sorted: [Habit] {
        list.sorted {
            if $0.active != $1.active { return $0.active }
            if $0.minutes != $1.minutes { return $0.minutes < $1.minutes }
            return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }
    var due: [Habit] {
        sorted.filter { $0.open(now) && !$0.done(now) }.sorted { $0.start(now) < $1.start(now) }
    }
    var upcoming: [Habit] {
        sorted.filter { $0.active && $0.next(now) < Calendar.current.startOfDay(for: now).addingDays(1) }
            .sorted { $0.next(now) < $1.next(now) }
    }
    var focus: Habit? {
        if let step = WakeUsage.next(list, at: now),
            selected == nil || list.contains(where: { $0.id == selected && $0.isWakeCheck }) { return step }
        if let h = list.first(where: { $0.id == selected }) { return h }
        if let h = Routine.required(in: list, at: now) ?? due.first { return h }
        if let next = upcoming.first { return next }
        let active = sorted.filter(\.active)
        return active.filter { $0.done(now) }.max(by: { $0.completed! < $1.completed! })
            ?? active.min(by: { $0.next(now) < $1.next(now) }) ?? sorted.first
    }
    var titles: [HabitLabel] {
        var all = sorted.map { HabitLabel(id: $0.id, title: $0.title, symbol: $0.symbol) }
        var seen = Set(all.map(\.id))
        for v in journal.visits.reversed() where seen.insert(v.habitID).inserted {
            all.append(HabitLabel(id: v.habitID, title: v.title, symbol: v.symbol))
        }
        return all
    }
    func visit(for h: Habit) -> Visit? {
        journal.visits.last { $0.habitID == h.id && $0.completed == h.completed && h.completed != nil }
    }
    private func saveJournal() {
        guard canWrite else { return }
        do {
            try file.save(journal)
            Routine.prefs.removeObject(forKey: Routine.previousMorning)
            historyError = nil
        } catch { historyError = "History couldn’t be saved. Check your available storage and try again." }
    }
    func addNote(_ note: String, to visit: Visit) {
        journal.setNote(note, for: visit.id)
        saveJournal()
    }
    func answerMorning(_ answer: StayAnswer, visit: Visit) {
        let date = clock
        guard journal.answerMorning(answer, for: visit.id, at: date) else { return }
        now = date
        saveJournal()
        refreshAlerts()
    }
    func show(_ habit: Habit) {
        selected = habit.id
        tab = .today
    }
    func showDay(_ date: Date, for habit: UUID? = nil) {
        pickedDay = date
        filterID = habit
        tab = .history
    }

    func tick(force: Bool = false) {
        let time = clock
        let cal = Calendar.current
        let calendarChanged = calendar.timeZone != cal.timeZone || calendar.identifier != cal.identifier
        if !force && !calendarChanged && cal.isDate(now, equalTo: time, toGranularity: .minute) { return }
        let boundary =
            calendarChanged || !cal.isDate(now, inSameDayAs: time)
            || list.contains {
                $0.start(time) != $0.start(now) || $0.blocks(time) != $0.blocks(now)
                    || $0.open(time) != $0.open(now)
            }
        if !cal.isDate(now, inSameDayAs: time), cal.isDate(pickedDay, inSameDayAs: now) { pickedDay = time }
        calendar = cal
        now = time
        if boundary || force {
            journal.sync(list, at: time)
            saveJournal()
            if boundary {
                selected = nil
                refreshGate()
                refreshAlerts()
                #if BRUSH_LIVE
                updateLiveTimers()
                #endif
            }
        }
    }
    func activate() {
        pauseUsage(at: clock)
        tick(force: true)
        handleReminderOpen()
        redirect()
        #if SCREEN_TIME
        if enabled && AuthorizationCenter.shared.authorizationStatus == .denied { disableGate() }
        #endif
        refreshGate()
        readAlarm()
        refreshAlerts()
        #if BRUSH_LIVE
        updateLiveTimers()
        #endif
    }

    func redirect() {
        guard Routine.prefs.string(forKey: "redirect") != nil else { return }
        Routine.prefs.removeObject(forKey: "redirect")
        let time = clock
        usage = WakeUsage.read()
        guard let required = usage.required(in: list, at: time) else {
            // A redirect queued by the previous build can survive an upgrade.
            // Show the new balance without recording a blocked attempt.
            if let step = WakeUsage.next(list, at: time) { show(step) }
            return
        }
        now = time
        journal.sync(list, at: now)
        journal.recordReturn(to: required, at: time)
        saveJournal()
        // Keep an in-progress draft/note intact. Dismissing it reveals the due check.
        switch sheet {
        case .edit, .note, .wakePlan: break
        case .checkpoint(let id) where id == required.id: break
        case .timer(let id) where id == required.id: break
        default: sheet = nil
        }
        show(required)
    }
    func save(_ replacement: Habit?, replacing item: Habit) throws {
        let time = clock
        let alarmHabit = wakeHabit
        let wasSelected = morning?.habitID == item.id
        var updated = list.filter { $0.id != item.id }
        if var h = replacement {
            let original = list.first { $0.id == item.id }
            h.reconcile(previous: original, at: time)
            updated.append(h)
            if let original, (h.isWakeCheck || (wasSelected && morning?.alarm == true)),
                original.minutes != h.minutes || original.days != h.days {
                updated = Routine.aligned(updated, to: h, at: time)
            } else if h.isWakeCheck, !wasSelected, let alarmHabit, alarmHabit.isWakeCheck {
                updated = Routine.aligned(updated, to: alarmHabit, at: time)
            }
        }
        try commit(updated, at: time, schedule: true)
        if let alarmHabit {
            if let changed = list.first(where: { $0.id == alarmHabit.id }) {
                if alarmHabit.minutes != changed.minutes || alarmHabit.days != changed.days
                    || alarmHabit.active != changed.active
                {
                    saveArrival(nil)
                    syncAlarmAfterEdit()
                }
            } else {
                saveArrival(nil)
                let hadAlarm = plannedMorning?.alarm == true
                plannedMorning = nil
                Routine.prefs.removeObject(forKey: "morningPlan")
                if hadAlarm { syncAlarmAfterEdit() }
            }
        }
        if replacement == nil && filterID == item.id { filterID = nil }
        selected = replacement?.id
        if tab == .today || tab == .stats || tab == .history { tab = .today }
    }
    func alignWakeChecks(to h: Habit) throws {
        let time = clock
        let updated = Routine.aligned(list, to: h, at: time)
        if updated != list { try commit(updated, at: time, schedule: true) }
    }
    func toggleActive(_ h: Habit) {
        var updated = h
        updated.active.toggle()
        do { try save(updated, replacing: h) } catch { message = error.localizedDescription }
    }
    func duplicate(_ h: Habit) {
        var copy = h
        copy.id = UUID()
        copy.title += " copy"
        copy.resetTimer()
        copy.completed = nil
        copy.armed = nil
        sheet = .edit(copy)
    }
    func startTimer(_ h: Habit) {
        guard passFirstStop(h) else { return }
        if h.remaining(clock) == nil { controlTimer(h) }
        sheet = .timer(h.id)
    }
    func controlTimer(_ h: Habit, reset: Bool = false) {
        guard reset || passFirstStop(h) else { return }
        let time = clock
        var updated = list
        guard let i = updated.firstIndex(where: { $0.id == h.id }) else { return }
        if reset { updated[i].resetTimer() } else { updated[i].toggleTimer(at: time) }
        do {
            try commit(updated, at: time, liveStart: reset ? nil : h.id)
        } catch { message = error.localizedDescription }
    }
    func action(_ h: Habit) -> String {
        if checking { return "Checking photo…" }
        if !h.open(now) || !h.active { return "Edit schedule" }
        if h.done(now) { return "View history" }
        switch h.proof {
        case .whoop: return "Verify WHOOP Journal"
        case .manual: return "Mark complete"
        case .photo: return h.photoAction
        case .timer:
            if let left = h.remaining(clock) { return left <= 0 ? "Finish timer" : "Open timer" }
            return "Start \(h.duration.durationText) timer"
        }
    }
    func perform(_ h: Habit) {
        tick()
        if h.isBathroomMirror, let next = WakeUsage.next(list, at: clock), next.proof == .whoop {
            show(next)
            sheet = .whoop(next.id)
            return
        }
        if !h.open(now) {
            sheet = .edit(h)
            return
        }
        if h.done(now) {
            showDay(h.start(now), for: h.id)
            return
        }
        guard passFirstStop(h) else { return }
        switch h.proof {
        case .whoop: sheet = .whoop(h.id)
        case .manual: finish(h)
        case .timer:
            if h.remaining(clock) == 0 { finish(h) } else { startTimer(h) }
        case .photo:
            guard UIImagePickerController.isCameraDeviceAvailable(h.selfie ? .front : .rear) else {
                #if targetEnvironment(simulator)
                message =
                    "Photo checks need an iPhone with a camera and Apple Intelligence image support. In Simulator, try a timer or a check-in."
                #else
                message = "The camera is unavailable. Check your camera permissions in Settings and try again."
                #endif
                return
            }
            if let issue = Check.modelIssue {
                message = issue
                return
            }
            Task {
                guard await AVCaptureDevice.requestAccess(for: .video) else {
                    message = "Allow camera access in Settings → Off Pillow, then try again."
                    return
                }
                opened = clock
                camera = h
            }
        }
    }
    func received(_ image: UIImage?, for h: Habit) {
        camera = nil
        guard let image else { return }
        checking = true
        Task {
            defer { checking = false }
            do {
                guard try await Check.accepts(image, habit: h) else {
                    retake = h
                    message = "Couldn’t confirm the photo. \(h.photoInstructions)"
                    return
                }
                let keep = h.isBathroomMirror && MirrorChoice.keepsPhotos
                finish(h, verifiedPhotoFrom: opened)
                if keep, let completed = list.first(where: { $0.id == h.id })?.completed,
                    completed >= opened, completed != h.completed, MirrorChoice.keepsPhotos {
                    do {
                        let aligned = try await MirrorArchive.shared.keep(image, at: completed)
                        if !aligned { message = "Photo saved in full. No clear face was found for alignment." }
                    } catch { message = "Mirror check complete. The photo couldn’t be stored privately, so it was skipped." }
                }
            } catch { message = "Couldn’t check that photo on this device. Please try again." }
        }
    }
    func verifyJournal(_ data: Data, id: UUID? = nil) async throws -> String {
        let began = clock
        guard !checking else { throw JournalCheckError.busy }
        let candidates = list.filter {
            $0.proof == .whoop && $0.open(began) && !$0.done(began) && (id == nil || id == $0.id)
        }
        guard let h = candidates.first, candidates.count == 1, !needsFirstStop(h, at: began)
        else { throw JournalCheckError.noTask }
        let day = h.journalDate(began)
        checking = true
        defer { checking = false }
        try await JournalScreenshot.verify(data, for: day)
        try Task.checkCancellation()
        guard list.contains(h), h.acceptsJournal(day: day, started: began, at: clock)
        else { throw JournalCheckError.expired }
        finish(h, receipt: (day, began))
        guard list.contains(where: { $0.id == h.id && $0.done(clock) }) else { throw JournalCheckError.expired }
        if case .whoop = sheet { sheet = nil }
        if let phase = allowance, phase.stage == .mirror, !phase.exhausted {
            return "WHOOP verified. \(phase.label) shared time available before your mirror photo."
        }
        if let next = usage.required(in: list, at: clock) {
            show(next)
            return "WHOOP verified. Next up is \(next.title)."
        }
        return "WHOOP verified. Your required checks are complete."
    }
    private func finish(_ h: Habit, verifiedPhotoFrom: Date? = nil, receipt: (day: Date, began: Date)? = nil) {
        let time = clock
        if h.isBathroomMirror && WakeUsage.next(list, at: time)?.proof == .whoop { return }
        if h.proof == .whoop {
            guard let receipt, h.acceptsJournal(day: receipt.day, started: receipt.began, at: time) else { return }
        }
        if h.proof == .photo, !h.acceptsCapture(opened: verifiedPhotoFrom, at: time) {
            message = "A new check has started. Take another photo."
            return
        }
        var updated = list
        guard let i = updated.firstIndex(where: { $0.id == h.id }),
            h == updated[i], h.open(time), !h.done(time), !needsFirstStop(h, at: time),
            h.proof != .timer || h.remaining(time) == 0
        else { return }
        let trace = morning.flatMap { MorningTrace(plan: $0, arrival: arrival, habit: h, finished: time) }
        updated[i].completed = time
        updated[i].resetTimer()
        do {
            try commit(updated, at: time) { log in
                log.record(h, at: time, seconds: h.remaining(time) == 0 ? h.duration : 0, morning: trace)
            }
            selected = h.id
            finishedID = h.id
            tab = .today
        } catch { message = error.localizedDescription }
    }
    func undo(_ h: Habit) {
        let time = clock
        var updated = list
        guard let i = updated.firstIndex(where: { $0.id == h.id }), h.done(time), h == updated[i] else { return }
        updated[i].completed = nil
        do {
            try commit(updated, at: time) { log in log.undo(h) }
            if h.id == morning?.habitID { saveArrival(nil) }
            finishedID = nil
        } catch { message = error.localizedDescription }
    }

    private func commit(
        _ updated: [Habit], at time: Date, schedule: Bool = false, liveStart: UUID? = nil,
        edit: (inout Journal) -> Void = { _ in }
    ) throws {
        if updated.reduce(0, { $0 + $1.notificationCount }) > 64 {
            throw NSError(
                domain: "Brush", code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Too many reminder times. Turn off a reminder or select every day."
                ])
        }
        #if SCREEN_TIME
        if enabled && schedule { try Gate.sync(updated) }
        #endif
        if list.filter(\.isWakeCheck) != updated.filter(\.isWakeCheck) { pauseUsage(at: time) }
        try Routine.save(updated)
        journal.sync(list, at: time)
        edit(&journal)
        list = updated
        now = time
        journal.sync(list, at: now)
        saveJournal()
        refreshGate()
        refreshAlerts()
        #if BRUSH_LIVE
        updateLiveTimers(starting: liveStart)
        #endif
    }
    private func refreshGate() {
        #if SCREEN_TIME
        Gate.refresh()
        #endif
    }
    #if SCREEN_TIME
    func requestGate() {
        Task {
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                selection = Gate.allowed
                picking = true
            } catch { message = error.localizedDescription }
        }
    }
    func enableGate() {
        do {
            try Gate.enable(selection, list: &list)
            enabled = true
        } catch { message = error.localizedDescription }
        picking = false
    }
    func disableGate() {
        Gate.disable()
        enabled = false
    }
    #endif

    func refreshAlerts() {
        #if DEBUG && targetEnvironment(simulator)
        if TestScene.enabled { return }
        #endif
        reminders?.cancel()
        let snapshot = list
        reminders = Task { @MainActor in
            do {
                let center = UNUserNotificationCenter.current()
                let wake = morning
                let ringing = alarmIsSet ? wake?.habitID : nil
                let needs = snapshot.contains {
                    $0.active
                        && ($0.notify && $0.id != ringing || $0.id == wake?.habitID && (wake?.followUp ?? 0) > 0)
                }
                let status = await center.notificationSettings().authorizationStatus
                guard !Task.isCancelled else { return }
                if needs && status == .notDetermined {
                    _ = try await center.requestAuthorization(options: [.alert, .sound])
                }
                alertStatus = await center.notificationSettings().authorizationStatus
                guard !Task.isCancelled else { return }
                let requests = Self.alerts(
                    for: snapshot, at: clock, wake: wake, ringing: ringing, follow: currentWakeVisit)
                let existing = await center.pendingNotificationRequests()
                guard !Task.isCancelled else { return }
                let wanted = Set(requests.map(\.identifier))
                let obsolete = existing.map(\.identifier).filter { !wanted.contains($0) }
                center.removePendingNotificationRequests(withIdentifiers: obsolete)
                guard alertStatus != .denied else { return }
                for request in requests {
                    guard !Task.isCancelled else { return }
                    try await center.add(request)
                }
            } catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
    }
    static func alerts(
        for list: [Habit], at now: Date, wake: MorningPlan? = nil, ringing: UUID? = nil, follow: Visit? = nil
    ) -> [UNNotificationRequest] {
        var alerts = [UNNotificationRequest]()
        for h in list where h.active && h.notify && h.id != ringing {
            let content = UNMutableNotificationContent()
            content.userInfo = ["routine": h.id.uuidString]
            content.title = h.title
            content.body =
                h.hasGuide
                ? "Start the brushing guide or take your photo." : "Time for your \(h.proof.rawValue.lowercased())."
            content.sound = .default
            if let wake, h.id == wake.habitID {
                content.title = "Time to get up"
                switch wake.method {
                case .direct:
                    content.body =
                        h.isBathroomMirror
                        ? "Take a bathroom mirror photo to open your selected apps."
                        : "Start your morning with \(h.title)."
                case .walk: content.body = "Take your phone and walk \(wake.steps) steps before you scroll."
                case .scan: content.body = "Head to your first stop and scan your code."
                }
            }
            for day in h.days.count == 7 ? [0] : h.days.sorted() {
                var parts = DateComponents(hour: h.hour, minute: h.minute)
                if day != 0 { parts.weekday = day }
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
                alerts.append(.init(identifier: "\(h.id)-\(day)", content: content, trigger: trigger))
            }
        }
        if alerts.count < 64, let follow, let trace = follow.morning, trace.answer == nil,
            let when = trace.followDate, when > now, when < follow.end, (wake?.followUp ?? 0) > 0
        {
            let content = UNMutableNotificationContent()
            content.userInfo = ["routine": follow.habitID.uuidString, "visit": follow.id]
            content.title = "Still up?"
            content.body = "How did the first few minutes of your morning go?"
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, when.timeIntervalSince(now)), repeats: false)
            alerts.append(.init(identifier: "morning.followUp", content: content, trigger: trigger))
        }
        for h in list where h.active && h.notify && h.isTimer && alerts.count < 64 {
            guard let end = h.deadline(now), end > now, end < h.end(now) else { continue }
            let content = UNMutableNotificationContent()
            content.userInfo = ["routine": h.id.uuidString]
            content.title = h.title
            content.body = h.hasGuide ? "Time’s up. Take your photo to finish." : "Time’s up. Check in to finish."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, end.timeIntervalSince(now)), repeats: false)
            alerts.append(.init(identifier: "timer-\(h.id)", content: content, trigger: trigger))
        }
        return alerts
    }
}

struct HabitLabel: Identifiable {
    let id: UUID
    let title: String
    let symbol: String
}
extension Date {
    func addingDays(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: self)! }
    var timeOnly: String { formatted(date: .omitted, time: .shortened) }
    var monthAndDay: String { formatted(.dateTime.month(.abbreviated).day()) }
    func relativeDay(_ now: Date) -> String {
        let c = Calendar.current
        if c.isDate(self, inSameDayAs: now) { return "Today" }
        if c.isDate(self, inSameDayAs: now.addingDays(1)) { return "Tomorrow" }
        if c.isDate(self, inSameDayAs: now.addingDays(-1)) { return "Yesterday" }
        return formatted(.dateTime.weekday(.wide))
    }
}
extension Int {
    var durationText: String {
        let m = self / 60
        let sec = self % 60
        if m == 0 { return "\(sec) sec" }
        if sec != 0 { return "\(m) min \(sec) sec" }
        return m >= 60 ? (m % 60 == 0 ? "\(m/60) hr" : "\(m/60) hr \(m%60) min") : "\(m) min"
    }
    var asClock: String {
        var c = Calendar.current
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        let time = c.date(
            from: DateComponents(year: 2026, month: 1, day: 1, hour: self / 60 % 24, minute: self % 60))!
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = c.timeZone
        return time.formatted(style)
    }
    var countdown: String { String(format: "%d:%02d", self / 60, self % 60) }
}
