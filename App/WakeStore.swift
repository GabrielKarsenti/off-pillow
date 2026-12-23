import Foundation
import SwiftUI

extension BrushStore {
    var morning: MorningPlan? {
        if let configured = plannedMorning, list.contains(where: { $0.id == configured.habitID }) {
            return configured
        }
        return MorningPlan.suggested(in: list)
    }
    var wakeHabit: Habit? {
        guard let id = morning?.habitID else { return nil }
        return list.first { $0.id == id }
    }
    var currentWakeVisit: Visit? {
        guard let h = wakeHabit, h.active, h.done(clock) else { return nil }
        return visit(for: h)
    }
    func plan(for habit: Habit) -> MorningPlan? {
        guard let p = morning, p.habitID == habit.id, habit.active else { return nil }
        return p
    }
    func needsFirstStop(_ h: Habit, at date: Date) -> Bool {
        guard let plan = plan(for: h), plan.method != .direct, h.open(date), !h.done(date) else { return false }
        return arrival?.applies(to: plan, habit: h, at: date) != true
    }
    func passFirstStop(_ h: Habit) -> Bool {
        guard needsFirstStop(h, at: clock) else { return true }
        show(h)
        sheet = .checkpoint(h.id)
        return false
    }
    func saveArrival(_ event: MorningArrival?) {
        arrival = event
        if let event {
            Routine.prefs.set(try? JSONEncoder().encode(event), forKey: "morningArrival")
        } else {
            Routine.prefs.removeObject(forKey: "morningArrival")
        }
    }
    func reachStop(plan: MorningPlan, evidence: MorningEvidence, start: Date) -> Bool {
        let instant = clock
        guard plan == morning, let habit = wakeHabit, needsFirstStop(habit, at: instant),
            let arrival = plan.checkpoint(habit: habit, evidence: evidence, began: start, at: instant)
        else { return false }
        // Refresh the minute clock before exposing the receipt. The home page
        // would otherwise see a future-dated arrival until the next minute.
        tick(force: true)
        saveArrival(arrival)
        show(habit)
        return true
    }
    func showWakePlan() {
        if list.isEmpty { sheet = .edit(.bathroomMirror) } else { sheet = .wakePlan }
    }
    func handleReminderOpen() {
        let h: Habit
        if let route = ReminderRoute.pending {
            ReminderRoute.pending = nil
            guard let target = list.first(where: { $0.id == route.habit && $0.active }) else { return }
            if let expected = route.visit {
                guard let visit = currentWakeVisit, visit.id == expected, visit.habitID == target.id,
                    (morning?.followUp ?? 0) > 0,
                    visit.morning?.canAnswer(at: clock, end: visit.end) == true
                else { return }
            } else {
                guard target.open(clock), !target.done(clock) else { return }
            }
            h = target
        } else {
            guard Routine.prefs.bool(forKey: "openMorningFromAlarm") else { return }
            Routine.prefs.removeObject(forKey: "openMorningFromAlarm")
            guard let alarmTask = wakeHabit, alarmTask.active else { return }
            h = alarmTask
        }
        tick()
        switch sheet {
        case .edit, .wakePlan, .note: break
        case .timer(let id) where id == h.id: break
        case .checkpoint(let id) where id == h.id: break
        default: sheet = nil
        }
        show(h)
    }
    func applyMorning(_ plan: MorningPlan) async throws {
        guard plan.ready, let h = list.first(where: { $0.id == plan.habitID }), !changingAlarm else {
            throw WakeAlarm.Problem.missing
        }
        changingAlarm = true
        defer { changingAlarm = false }
        let bytes = try JSONEncoder().encode(plan)
        if plan.alarm {
            try await WakeAlarm.set(for: h, ask: true)
        } else if plannedMorning?.alarm == true || alarmIsSet || WakeAlarm.current != nil {
            try WakeAlarm.cancel()
        }
        if h.isWakeCheck || plan.alarm { try alignWakeChecks(to: h) }
        plannedMorning = plan
        Routine.prefs.set(bytes, forKey: "morningPlan")
        if arrival?.applies(to: plan, habit: h, at: clock) != true { saveArrival(nil) }
        alarmProblem = nil
        alarmIsSet = plan.alarm
        refreshAlerts()
        if tab == .today { selected = h.id }
    }
    func readAlarm() {
        guard !changingAlarm else { return }
        guard plannedMorning?.alarm == true, let h = wakeHabit, h.active else {
            alarmIsSet = false
            return
        }
        alarmIsSet = WakeAlarm.matches(h)
        alarmProblem = alarmIsSet ? nil : WakeAlarm.Problem.missing.localizedDescription
    }
    // Alarm configuration and the task share a single local schedule.
    // A background refresh can never prompt for alarm permission.
    func syncAlarmAfterEdit() {
        guard !changingAlarm else { return }
        guard plannedMorning?.alarm == true, let h = wakeHabit, h.active else {
            if alarmIsSet || plannedMorning?.alarm == true || alarmProblem != nil || WakeAlarm.current != nil {
                do {
                    try WakeAlarm.cancel()
                    alarmProblem = nil
                } catch {
                    alarmProblem = "Couldn’t remove the old alarm. Check your wake plan."
                    message = alarmProblem!
                }
            }
            alarmIsSet = false
            refreshAlerts()
            return
        }
        changingAlarm = true
        alarmIsSet = false
        Task { @MainActor in
            let scheduled = h
            defer {
                changingAlarm = false
                refreshAlerts()
                if wakeHabit?.id != scheduled.id || wakeHabit?.minutes != scheduled.minutes
                    || wakeHabit?.days != scheduled.days || wakeHabit?.active != true
                {
                    syncAlarmAfterEdit()
                }
            }
            do {
                try await WakeAlarm.set(for: scheduled, ask: false)
                alarmProblem = nil
                alarmIsSet = true
            } catch {
                do {
                    try WakeAlarm.cancel()
                    alarmProblem = "Your wake alarm is off. Save your wake plan again or use Clock."
                } catch {
                    alarmProblem = "Your alarm may still ring at the previous time. Check your wake plan."
                }
                message = alarmProblem ?? "Check your wake alarm."
            }
        }
    }
}
