#if !SCREEN_TIME
import AppIntents
import SwiftUI

struct CheckBrushRoutines: AppIntent {
    static let title: LocalizedStringResource = "Check Off Pillow"
    static let description = IntentDescription(
        "Show the next step when you open a chosen app before finishing your morning or another required routine.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @MainActor func perform() async throws -> some IntentResult {
        guard OffPillowDevice.isSupported else { return .result() }
        let time = Date()
        guard let habit = WakeUsage.handle(.opened(nil), list: Routine.load(at: time), at: time) else { return .result() }
        try await RoutineRedirect.request(habit) {
            if systemContext.currentMode != .foreground {
                try await continueInForeground(alwaysConfirm: false)
            }
        }
        return .result()
    }
}

struct PauseWakeAllowance: AppIntent {
    static let title: LocalizedStringResource = "Pause Off Pillow Time"
    static let description = IntentDescription("Pause the shared clock when leaving Instagram or TikTok.")
    static let supportedModes: IntentModes = .background
    @MainActor func perform() async throws -> some IntentResult {
        guard OffPillowDevice.isSupported else { return .result() }
        let now = Date()
        WakeUsage.handle(.closed(nil), list: Routine.load(at: now), at: now)
        return .result()
    }
}

/// Both forms of the Shortcuts action must make the same transition. A
/// declined foreground request cannot become a return on the next launch.
@MainActor enum RoutineRedirect {
    static func request(_ habit: Habit, foreground: () async throws -> Void) async throws {
        let id = habit.id.uuidString
        Routine.prefs.set(id, forKey: "redirect")
        do {
            try await foreground()
        } catch {
            if Routine.prefs.string(forKey: "redirect") == id {
                Routine.prefs.removeObject(forKey: "redirect")
            }
            throw error
        }
        NotificationCenter.default.post(name: .brushRedirect, object: nil)
    }
}

extension Notification.Name {
    static let brushRedirect = Notification.Name("BrushRedirect")
}

struct BrushShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckBrushRoutines(), phrases: ["Check my \(.applicationName) morning"],
            shortTitle: "Check Off Pillow", systemImageName: "sunrise.fill")
    }
}

struct AutomationHelp: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showSetup = false
    let habits: [Habit]
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(
                        "When you open a chosen app, Shortcuts can bring you back to Off Pillow until you finish your required routines. The other app may appear briefly."
                    )
                }
                Section("App activity") {
                    Text(
                        "Check Off Pillow keeps your existing redirect anonymous. For app names and estimated time, use the separate actions below."
                    )
                    Button("Connect app activity", systemImage: "chart.bar.fill") { showSetup = true }
                }
                Section("Shared time") {
                    Text(
                        "1. In Shortcuts, open an existing app automation. To create one, tap + and choose Automation from the Edit menu."
                    )
                    Text(
                        "2. Choose App and Is Opened. For shared time, select only Instagram and TikTok. Leave YouTube and other apps unchecked."
                    )
                    Text(
                        "3. Enable the automation and choose Run Immediately if asked. Add the action Check Off Pillow."
                    )
                    Text("4. Allow Off Pillow to open when requested. Add a second automation for the same two apps. Choose Is Closed, Run Immediately and Pause Off Pillow Time.")
                    Text("The estimate counts time between the open and close signals. If a close is missed, time can keep running. A redirect happens on the next open or switch after time runs out.")
                    Button("Open Shortcuts", systemImage: "arrow.up.right.square") {
                        openURL(URL(string: "shortcuts://")!)
                    }
                }
                Section("Required routines") {
                    let required = habits.filter { $0.active && $0.block }
                    if required.isEmpty { Text("None selected") }
                    ForEach(required) { h in
                        Label(h.title, systemImage: h.symbol)
                        Text(
                            h.blocks(.now)
                                ? "Due now" : "Next · \(h.next(.now).formatted(date:.abbreviated,time:.shortened))"
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text(
                        "Off Pillow only receives the app name when a named action runs. Check enabled triggers in Shortcuts."
                    )
                    Text(
                        "Edit a routine to include or exclude it. New or rescheduled routines start redirecting at their next scheduled time. A redirect can be bypassed and only runs when a selected app opens."
                    )
                }
            }
            .sheet(isPresented: $showSetup) { AppConnectionHelp() }
            .navigationTitle("App redirects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
struct AppConnectionHelp: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var selected = TrackedApp.instagram
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Choose app", selection: $selected) {
                        ForEach(TrackedApp.allCases) { app in Text(app.name).tag(app) }
                    }.pickerStyle(.segmented)
                    Text(
                        "Each app needs its own pair in Shortcuts. Use Run Immediately. The app selected in the trigger must match the name in the action."
                    )
                }
                Section("1   When \(selected.name) opens") {
                    Label("App → \(selected.name) → Is Opened", systemImage: "arrow.up.forward.app")
                    Text(
                        "Use Off Pillow’s Record App Open action. Set App to \(selected.name). Allow it to open Off Pillow when a routine is due."
                    )
                    Text(
                        "This action already checks routines. Replace the old check for \(selected.name) instead of running both. Keep the other apps covered by their existing trigger until you move each one."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("2   When \(selected.name) closes") {
                    Label("App → \(selected.name) → Is Closed", systemImage: "arrow.down.backward.square")
                    Text(
                        "Use Record App Close with App set to \(selected.name). This runs in the background and never redirects."
                    )
                }
                Section("3   Check the connection") {
                    Text(
                        "Open \(selected.name), then switch away. Look for Open and Close under Signals received in Stats → App activity. Repeat for the other two apps."
                    )
                    Button("Open Shortcuts", systemImage: "arrow.up.right.square") {
                        openURL(URL(string: "shortcuts://")!)
                    }
                }
                Section {
                    Text(
                        "Only include Instagram, TikTok and YouTube. Don’t select Off Pillow or Shortcuts. Other apps stay outside this setup."
                    )
                    Text(
                        "An open or switch can briefly show the chosen app. These events provide estimates and can’t recover earlier usage."
                    )
                }
            }.navigationTitle("Connect app activity").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
#endif
