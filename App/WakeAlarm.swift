import AlarmKit
import AppIntents
import AudioToolbox
import Foundation
import SwiftUI

extension Notification.Name {
    static let morningOpened = Notification.Name("morning.opened")
}

struct OpenMorningIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start my morning"
    static var isDiscoverable: Bool { false }
    static var supportedModes: IntentModes { .foreground }

    @MainActor func perform() async throws -> some IntentResult {
        guard OffPillowDevice.isSupported else { return .result() }
        // Acknowledging the sound is separate from completing a task.
        if WakeAlarm.isSounding { try? AlarmManager.shared.stop(id: WakeAlarm.id) }
        Routine.prefs.set(true, forKey: "openMorningFromAlarm")
        NotificationCenter.default.post(name: .morningOpened, object: nil)
        return .result()
    }
}

private struct MorningAlarmData: AlarmMetadata {}

@MainActor enum WakeAlarm {
    // This identifier belongs to our app. Never touch alarms from other sources.
    static let id = UUID(uuidString: "241A498E-6D6D-48CA-AB1A-19A1B22D3B4A")!
    private static let manager = AlarmManager.shared
    static let enabledAtKey = "wakeAlarmEnabledAt"
    static var enabledAt: Date? { Routine.prefs.object(forKey: enabledAtKey) as? Date }

    enum Problem: LocalizedError {
        case needsPermission, missing, unavailable
        var errorDescription: String? {
            switch self {
            case .needsPermission: "Allow alarms for Off Pillow in Settings, or leave the wake alarm off."
            case .missing: "The wake alarm isn’t scheduled. Save your wake plan again or use the Clock app."
            case .unavailable: "Set an alarm from the app on your iPhone."
            }
        }
    }

    static func schedule(for habit: Habit) -> Alarm.Schedule {
        let week: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let repeatDays = habit.days.sorted().compactMap { week.indices.contains($0 - 1) ? week[$0 - 1] : nil }
        return .relative(.init(time: .init(hour: habit.hour, minute: habit.minute), repeats: .weekly(repeatDays)))
    }
    static var current: Alarm? {
        guard manager.authorizationState == .authorized else { return nil }
        return try? manager.alarms.first { $0.id == id }
    }
    static var isSounding: Bool { current?.state == .alerting }
    static func matches(_ h: Habit) -> Bool {
        guard let alarm = current, case .relative(let actual) = alarm.schedule,
            case .relative(let desired) = schedule(for: h), actual.time == desired.time,
            case .weekly(let a) = actual.repeats, case .weekly(let b) = desired.repeats
        else { return false }
        return Set(a) == Set(b)
    }
    static func cancel() throws {
        if manager.authorizationState == .authorized, try manager.alarms.contains(where: { $0.id == id }) {
            try manager.cancel(id: id)
        }
        Routine.prefs.removeObject(forKey: enabledAtKey)
    }
    static func set(for habit: Habit, ask: Bool) async throws {
        #if DEBUG && targetEnvironment(simulator)
        if TestScene.enabled && TestScene.env["BRUSH_ALARM_TEST"] != "1" { throw Problem.unavailable }
        #endif
        guard habit.active, !habit.days.isEmpty else { throw Problem.missing }
        if ask && manager.authorizationState == .notDetermined { _ = try await manager.requestAuthorization() }
        guard manager.authorizationState == .authorized else { throw Problem.needsPermission }
        if matches(habit), enabledAt != nil { return }
        let start = Date()
        let begin = AlarmButton(text: "Open Off Pillow", textColor: .white, systemImageName: "sunrise.fill")
        let presentation = AlarmPresentation(
            alert: .init(title: habit.isBathroomMirror ? "Time for your mirror photo" : "Time to get up",
                         secondaryButton: begin, secondaryButtonBehavior: .custom))
        let attributes = AlarmAttributes(
            presentation: presentation, metadata: MorningAlarmData(), tintColor: Color(rgb: 0xFF884B))
        let config = AlarmManager.AlarmConfiguration.alarm(
            schedule: schedule(for: habit), attributes: attributes,
            secondaryIntent: OpenMorningIntent(), sound: .default)
        _ = try await manager.schedule(id: id, configuration: config)
        guard matches(habit) else { throw Problem.missing }
        Routine.prefs.set(start, forKey: enabledAtKey)
    }
}

extension BrushStore {
    var mirrorPulsing: Bool {
        guard alarmIsSet, let plan = plannedMorning, let h = wakeHabit else { return false }
        return plan.wantsMirrorPulse(for: h, enabledAt: WakeAlarm.enabledAt, now: now)
    }

    // Only silence an alert once our scene is active. Background App Intents
    // must never dismiss a ringing alarm. stop(id:) preserves the weekly schedule.
    func openedDuringAlarm() {
        guard UIApplication.shared.applicationState == .active, WakeAlarm.isSounding else { return }
        do {
            try AlarmManager.shared.stop(id: WakeAlarm.id)
            if let h = wakeHabit, h.active {
                Routine.prefs.set(h.start(clock), forKey: WakeAlarm.enabledAtKey)
                tick(force: true)
                show(h)
            }
        } catch {
            alarmProblem = "Use Stop on the iPhone alarm. The mirror check is still due."
        }
    }
}

struct WakeAlarmObserver: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let store: BrushStore
    func body(content: Content) -> some View {
        content
            .task(id: phase) { @MainActor in
                guard phase == .active else { return }
                #if DEBUG && targetEnvironment(simulator)
                if TestScene.enabled { return }
                #endif
                store.openedDuringAlarm()
                for await _ in AlarmManager.shared.alarmUpdates {
                    guard !Task.isCancelled, phase == .active else { return }
                    store.openedDuringAlarm()
                    store.readAlarm()
                }
            }
            .task(id: phase == .active && store.mirrorPulsing) { @MainActor in
                guard phase == .active, store.mirrorPulsing else { return }
                #if targetEnvironment(simulator)
                return
                #else
                while !Task.isCancelled, phase == .active, store.mirrorPulsing {
                    if UIApplication.shared.applicationState == .active {
                        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                    }
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                }
                #endif
            }
    }
}
