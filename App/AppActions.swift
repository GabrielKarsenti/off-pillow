#if !SCREEN_TIME
import AppIntents
import Foundation

enum FeedChoice: String, AppEnum {
    case instagram, tiktok, youtube
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "App"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .instagram: "Instagram", .tiktok: "TikTok", .youtube: "YouTube",
    ]
    var app: TrackedApp {
        switch self {
        case .instagram: .instagram
        case .tiktok: .tiktok
        case .youtube: .youtube
        }
    }
}

extension Notification.Name {
    static let activityChanged = Notification.Name("OffPillowActivityChanged")
}

@MainActor enum AppSignals {
    static func log(_ item: AppEvent) {
        guard !Routine.prefs.bool(forKey: "pauseAppInsights") else { return }
        do {
            try AppLedger().append(item)
            Routine.prefs.removeObject(forKey: "activityWriteFailed")
        } catch {
            // App statistics are optional. A failed write can never disable a redirect.
            Routine.prefs.set(true, forKey: "activityWriteFailed")
        }
        NotificationCenter.default.post(name: .activityChanged, object: nil)
    }
    static func opening(_ app: TrackedApp, at time: Date, list: [Habit]) -> Habit? {
        // The shared action uses the app picker in Shortcuts. A named YouTube
        // action can still record usage without invoking either morning check.
        let eligible = app == .youtube ? list.filter { !$0.isBathroomMirror && $0.proof != .whoop } : list
        let required = app == .youtube ? Routine.required(in: eligible, at: time)
            : WakeUsage.handle(.opened(app), list: eligible, at: time)
        log(AppEvent(app, required == nil ? .opened : .redirected, at: time))
        return required
    }
}

/// A separate action keeps the parameterless CheckBrushRoutines identifier and
/// input signature valid for already configured phones.
struct RecordFeedOpen: AppIntent {
    static let title: LocalizedStringResource = "Record App Open"
    static let description = IntentDescription(
        "Record which app opened and check whether a required routine should bring you back to Off Pillow.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @Parameter(title: "App") var feed: FeedChoice
    static var parameterSummary: some ParameterSummary { Summary("Record \(\.$feed) opening and check routines") }

    @MainActor func perform() async throws -> some IntentResult {
        guard OffPillowDevice.isSupported else { return .result() }
        let time = Date()
        guard let habit = AppSignals.opening(feed.app, at: time, list: Routine.load()) else { return .result() }
        try await RoutineRedirect.request(habit) {
            if systemContext.currentMode != .foreground {
                try await continueInForeground(alwaysConfirm: false)
            }
        }
        return .result()
    }
}

struct RecordFeedClose: AppIntent {
    static let title: LocalizedStringResource = "Record App Close"
    static let description = IntentDescription(
        "Finish an estimated app session in the background. This action never redirects.")
    static let supportedModes: IntentModes = .background
    @Parameter(title: "App") var feed: FeedChoice
    static var parameterSummary: some ParameterSummary { Summary("Record \(\.$feed) closing") }
    @MainActor func perform() async throws -> some IntentResult {
        guard OffPillowDevice.isSupported else { return .result() }
        let now = Date()
        if feed.app != .youtube {
            WakeUsage.handle(.closed(feed.app), list: Routine.load(at: now), at: now)
        }
        AppSignals.log(AppEvent(feed.app, .closed, at: now))
        return .result()
    }
}
#endif
