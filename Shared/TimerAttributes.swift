#if BRUSH_LIVE
import ActivityKit
import Foundation

/// The extension only receives anonymous timing data. No proof, notes or custom
/// routine names are sent to the Lock Screen.
struct BrushTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let start: Date
        let end: Date
        let pausedLeft: Int?
        var range: ClosedRange<Date> { start...max(start, end) }
        var fraction: Double {
            guard let left = pausedLeft else { return 0 }
            return 1 - min(1, max(0, Double(left) / max(1, end.timeIntervalSince(start))))
        }
    }

    let routine: UUID
    let brushing: Bool
    let needsPhoto: Bool
    var link: URL? { URL(string: "brush-routine://timer/\(routine.uuidString)") }
    var name: String { brushing ? "Brushing guide" : "Routine timer" }
}
#endif
