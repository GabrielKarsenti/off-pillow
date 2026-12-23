import CryptoKit
import Foundation

enum FirstStop: String, Codable, CaseIterable, Identifiable {
    case direct, walk, scan
    var id: Self { self }
    var label: String {
        switch self {
        case .direct: "Task only"
        case .walk: "Walk"
        case .scan: "Scan"
        }
    }
    var icon: String {
        switch self {
        case .direct: "sun.horizon.fill"
        case .walk: "figure.walk"
        case .scan: "barcode.viewfinder"
        }
    }
}

/// Only a salted fingerprint is needed to recognize a physical marker.
/// Never log, open a URL in, or retain a scanned payload.
struct PairedMarker: Codable, Equatable {
    private let salt: UUID
    private let digest: Data

    init?(payload: String) {
        guard !payload.isEmpty else { return nil }
        let salt = UUID()
        self.salt = salt
        digest = Self.fingerprint(payload, salt: salt)
    }
    func matches(_ payload: String) -> Bool {
        !payload.isEmpty && Self.fingerprint(payload, salt: salt) == digest
    }
    private static func fingerprint(_ payload: String, salt: UUID) -> Data {
        Data(SHA256.hash(data: Data((salt.uuidString + "\u{0}" + payload).utf8)))
    }
}

struct MorningPlan: Codable, Equatable {
    var habitID: UUID
    var method: FirstStop = .direct
    var destination: String
    var steps: Int = 15
    var marker: PairedMarker?
    var goal: Int? = 15
    var followUp: Int = 0
    var alarm = false

    // A plan switched on after today's ring time starts with the next
    // occurrence. Returning from a different app resumes the same cycle.
    func wantsMirrorPulse(for task: Habit, enabledAt: Date?, now: Date) -> Bool {
        guard alarm, let enabledAt, task.id == habitID, task.isBathroomMirror,
            task.open(now), task.start(now) >= enabledAt else { return false }
        return !task.done(now)
    }

    init(for h: Habit) {
        habitID = h.id
        if h.isBathroomMirror {
            destination = "Bathroom mirror"
            goal = nil
            return
        }
        switch h.symbol {
        case "mouth.fill": destination = "Bathroom sink"
        case "drop.fill", "cup.and.saucer.fill", "fork.knife": destination = "Kitchen"
        case "book.fill", "pencil", "laptopcomputer", "pencil.and.ruler.fill": destination = "Desk"
        case "shower.fill": destination = "Bathroom"
        case "figure.run", "figure.walk", "backpack.fill": destination = "Front door"
        default: destination = "Across the room"
        }
    }

    static func suggested(in list: [Habit]) -> MorningPlan? {
        let options = list.filter { $0.active && $0.hour < 12 }.sorted { $0.minutes < $1.minutes }
        guard
            let h = options.first(where: { $0.block && $0.isBathroomMirror })
                ?? options.first(where: { $0.block && $0.symbol == "mouth.fill" })
                ?? options.first(where: \.block) ?? options.first
        else { return nil }
        return MorningPlan(for: h)
    }

    var ready: Bool {
        !destination.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (method != .scan || marker != nil) && (5...200).contains(steps)
            && (goal.map { (1...180).contains($0) } ?? true) && (0...60).contains(followUp)
    }
    var firstAction: String {
        switch method {
        case .walk: "Walk \(steps) steps"
        case .scan: "Scan your code"
        case .direct: "First task"
        }
    }

    func accepts(_ evidence: MorningEvidence) -> Bool {
        switch (method, evidence) {
        case (.walk, .steps(let n)): return n >= steps
        case (.scan, .code(let value)): return marker?.matches(value) == true
        case (.scan, .away(let n)): return n >= Self.travelSteps
        default: return false
        }
    }
    static let travelSteps = 20
    func checkpoint(habit h: Habit, evidence: MorningEvidence, began: Date, at time: Date) -> MorningArrival? {
        guard ready, h.id == habitID, h.open(time), !h.done(time),
            began >= h.start(time), began <= time, accepts(evidence)
        else { return nil }
        return MorningArrival(plan: self, start: h.start(time), time: time, travel: evidence.isTravel)
    }
}

enum MorningEvidence {
    case steps(Int)
    case code(String)
    case away(Int)
    var isTravel: Bool {
        if case .away = self { return true }
        return false
    }
}

struct MorningArrival: Codable, Equatable {
    let plan: MorningPlan
    let start: Date
    let time: Date
    let travel: Bool
    func applies(to new: MorningPlan, habit h: Habit, at now: Date) -> Bool {
        guard h.id == new.habitID, plan.habitID == h.id,
            h.start(now) == start, time >= start, now >= time,
            plan.method == new.method, plan.destination == new.destination
        else { return false }
        switch new.method {
        case .direct: return false
        case .walk: return plan.steps >= new.steps
        case .scan: return plan.marker == new.marker && new.marker != nil
        }
    }
}

enum StayAnswer: String, Codable {
    case up, back
    var text: String { self == .up ? "Stayed up" : "Went back to bed" }
}

/// A timestamp of a real action, never a guess at when a person woke or slept.
struct MorningTrace: Codable, Equatable {
    let first: Date
    let kind: FirstStop
    let goal: Int?
    let travel: Bool
    let followDate: Date?
    var answer: StayAnswer?
    var answeredAt: Date?
    var isPhysical: Bool { kind != .direct }

    init?(plan: MorningPlan, arrival: MorningArrival?, habit: Habit, finished: Date) {
        guard plan.habitID == habit.id else { return nil }
        if plan.method == .direct {
            first = finished
            kind = .direct
            travel = false
        } else {
            guard let arrival, arrival.applies(to: plan, habit: habit, at: finished) else { return nil }
            first = arrival.time
            kind = arrival.travel ? .walk : plan.method
            travel = arrival.travel
        }
        goal = habit.isBathroomMirror ? nil : plan.goal
        let date = finished.addingTimeInterval(Double(plan.followUp * 60))
        followDate = plan.followUp > 0 && date < habit.end(finished) ? date : nil
    }

    func canAnswer(at time: Date, end: Date) -> Bool {
        guard let followDate, answer == nil else { return false }
        return followDate <= time && time < end
    }
}

struct MorningSummary {
    let total: Int
    let medianMinutes: Int?
    let withinGoal: Int
    let withGoal: Int
    let confirmedUp: Int
    let returned: Int
    let daysWithMovement: Int

    init(visits: [Visit]) {
        let observations = visits.compactMap { v -> (MorningTrace, TimeInterval)? in
            guard let t = v.morning, let done = v.completed, t.first <= done, t.first >= v.start else { return nil }
            return (t, t.first.timeIntervalSince(v.start))
        }
        let delays = observations.map(\.1).sorted()
        total = delays.count
        if delays.isEmpty {
            medianMinutes = nil
        } else {
            medianMinutes = Int(((delays[(total - 1) / 2] + delays[total / 2]) / 120).rounded())
        }
        let scores = observations.compactMap { trace, delay in
            trace.goal.map { delay <= Double($0 * 60) }
        }
        withGoal = scores.count
        withinGoal = scores.filter { $0 }.count
        confirmedUp = observations.filter { $0.0.answer == .up }.count
        returned = observations.filter { $0.0.answer == .back }.count
        daysWithMovement = observations.filter { $0.0.isPhysical }.count
    }
}
