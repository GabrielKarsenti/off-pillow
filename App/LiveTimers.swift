#if BRUSH_LIVE
import ActivityKit
import Foundation

@MainActor
final class LiveTimers {
    typealias TimerActivity = Activity<BrushTimerAttributes>
    private var queue: Task<Void, Never>?

    static var permitted: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    static let permissionHint = "Allow Live Activities for Off Pillow in Settings to see the countdown."

    /// Only a timer action can create a new activity. Opening the app, changing
    /// the clock, and Shortcuts invocations never resurrect a dismissed one.
    func refresh(
        _ habits: [Habit], at now: Date, enabled: Bool, start: UUID? = nil,
        report: @escaping @MainActor (Set<UUID>, String?) -> Void
    ) {
        let previous = queue
        queue = Task { @MainActor in
            await previous?.value
            var existing = Set<UUID>()
            let candidate = enabled && Self.permitted
            var problem: String? = enabled && !candidate ? Self.permissionHint : nil
            defer { report(existing, problem) }
            for activity in TimerActivity.activities {
                let id = activity.attributes.routine
                guard candidate, let habit = habits.first(where: { $0.id == id }),
                    activity.activityState == .active || activity.activityState == .stale,
                    let content = Self.content(habit, at: now), existing.insert(id).inserted
                else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                    continue
                }
                if content.state != activity.content.state {
                    await activity.update(content)
                }
            }
            guard candidate, let start, !existing.contains(start),
                let habit = habits.first(where: { $0.id == start }),
                let remaining = habit.remaining(now), remaining > 0
            else { return }
            guard let content = Self.content(habit, at: now) else {
                problem = "This timer crosses the routine’s next reset. It won’t appear on the Lock Screen."
                return
            }
            do {
                let attrs = BrushTimerAttributes(
                    routine: habit.id, brushing: habit.hasGuide && habit.symbol == "mouth.fill",
                    needsPhoto: habit.hasGuide)
                _ = try TimerActivity.request(attributes: attrs, content: content, pushType: nil)
                existing.insert(start)
            } catch {
                problem = "Couldn’t display this timer on the Lock Screen. \(error.localizedDescription)"
            }
        }
    }

    static func content(_ habit: Habit, at now: Date) -> ActivityContent<BrushTimerAttributes.ContentState>? {
        guard habit.active, habit.open(now), !habit.done(now), let start = habit.started,
            let left = habit.remaining(now), habit.duration > 0
        else { return nil }
        let end = start.addingTimeInterval(Double(habit.duration))
        guard end < habit.end(now) else { return nil }
        let paused = habit.pausedAt == nil ? nil : Int(ceil(left))
        let state = BrushTimerAttributes.ContentState(start: start, end: end, pausedLeft: paused)
        return ActivityContent(state: state, staleDate: paused == nil ? end : habit.end(now))
    }
}

extension BrushStore {
    func setLiveTimers(_ on: Bool, for id: UUID? = nil) {
        liveIssue = nil
        liveEnabled = on
        Routine.prefs.set(on, forKey: "liveTimers")
        if !on { liveIDs.removeAll() }
        let active = id ?? list.first(where: { ($0.remaining(clock) ?? 0) > 0 })?.id
        updateLiveTimers(starting: on ? active : nil)
    }
    func openTimerLink(_ url: URL) {
        guard url.scheme == "brush-routine", url.host == "timer", url.pathComponents.count == 2,
            let id = UUID(uuidString: url.lastPathComponent),
            let habit = list.first(where: { $0.id == id && $0.active }), habit.remaining(clock) != nil,
            !checking, camera == nil
        else { return }
        tick(force: true)
        show(habit)
        switch sheet {
        case .edit, .note, .wakePlan: return
        default: if passFirstStop(habit) { sheet = .timer(id) }
        }
    }
}
#endif
