#if SCREEN_TIME
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

enum Gate {
    static let store = ManagedSettingsStore(named: .init("brushing"))
    static var allowed: FamilyActivitySelection {
        guard let data = Routine.prefs.data(forKey: "allowed"),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        else { return FamilyActivitySelection() }
        return selection
    }
    static var enabled: Bool { Routine.prefs.bool(forKey: "blocking") }
    static func refresh() {
        let now = Date()
        guard enabled, Routine.load().contains(where: { $0.blocks(now) }) else {
            store.clearAllSettings()
            return
        }
        store.shield.applicationCategories = .all(except: allowed.applicationTokens)
        store.shield.webDomainCategories = .all()
    }
    static func sync(_ list: [Habit]) throws {
        let center = DeviceActivityCenter()
        let existing = Set(center.activities)
        let times = Set(list.filter { $0.active && $0.block }.map(\.minutes))
        var wanted = Set<DeviceActivityName>()
        do {
            for time in times {
                let name = DeviceActivityName("brush.\(time)")
                wanted.insert(name)
                if existing.contains(name) { continue }
                let end = (time + 1439) % 1440
                let schedule = DeviceActivitySchedule(intervalStart: .init(hour: time/60, minute: time%60),
                    intervalEnd: .init(hour: end/60, minute: end%60, second: 59), repeats: true)
                try center.startMonitoring(name, during: schedule)
            }
        } catch {
            center.stopMonitoring(Array(wanted.subtracting(existing)))
            throw error
        }
        let obsolete = existing.subtracting(wanted)
        if !obsolete.isEmpty { center.stopMonitoring(Array(obsolete)) }
    }
    static func enable(_ selection: FamilyActivitySelection, list: inout [Habit]) throws {
        let data = try JSONEncoder().encode(selection)
        if !enabled { for i in list.indices { list[i].armed = list[i].next(.now) } }
        try sync(list)
        try Routine.save(list)
        Routine.prefs.set(data, forKey: "allowed")
        Routine.prefs.set(true, forKey: "blocking")
        refresh()
    }
    static func disable() {
        Routine.prefs.set(false, forKey: "blocking")
        DeviceActivityCenter().stopMonitoring()
        store.clearAllSettings()
    }
}
#endif
