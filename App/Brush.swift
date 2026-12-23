import SwiftUI

#if SCREEN_TIME
import FamilyControls
#endif

@main struct BrushApp: App {
    @UIApplicationDelegateAdaptor(ReminderDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            if OffPillowDevice.isSupported {
                BrushRoot()
                    .defaultAppStorage(Routine.prefs)
                    .tint(.mist)
            } else {
                ContentUnavailableView(
                    "Off Pillow", systemImage: "iphone", description: Text("This build is for iPhone 17 Pro."))
            }
        }
    }
}

struct BrushRoot: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.verticalSizeClass) private var vertical
    @AppStorage("skyMinutes") private var skyMinutes = -1
    @AppStorage("coast") private var coast = false
    @AppStorage("bedroom") private var bedroom = true
    @AppStorage("sunrise") private var sunrise = 390
    @AppStorage("sunset") private var sunset = 1080
    @AppStorage("motion") private var motion = true
    @AppStorage("haptics") private var haptics = true
    @State private var store = BrushStore.shared
    @AppStorage("wakeLayout") private var style = WakeLayout.lake.rawValue
    private var layout: WakeLayout { WakeLayout(rawValue: style) ?? .lake }
    private var bright: Bool { store.tab == .today && store.showingWake && layout.light }
    @AppStorage(MirrorChoice.key) private var photoChoice = ""
    private var needsChoice: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if TestScene.enabled && TestScene.env["BRUSH_TEST_DATA"] != "consent" { return false }
        #endif
        return photoChoice.isEmpty
    }
    @State private var afterTimer: Habit?
    @State private var artwork = ArtworkScrollActivity()

    private var light: Light {
        Light(
            minute: skyMinutes < 0 ? LocalDay.minute(store.now) : skyMinutes,
            sunrise: sunrise, sunset: sunset, tint: store.bathroomFlow ? 0 : store.focus?.color ?? 0, coast: coast)
    }
    private var morningStarted: Bool {
        guard let h = store.wakeHabit, let p = store.morning else { return true }
        return h.done(store.now) || store.arrival?.applies(to: p, habit: h, at: store.now) == true
    }
    private var selection: Binding<BrushTab> {
        Binding(
            get: { store.tab },
            set: { next in
                if next == store.tab {
                    if next == .today { store.selected = nil }
                    if next == .history { store.pickedDay = store.now }
                }
                store.tab = next
            })
    }

    // Ported from RootView.homeTabs in No Flow Zone/Screens.swift. Leave the
    // lens, drag tracking, inset and scrolling edge to the system tab bar.
    var body: some View {
        @Bindable var state = store
        TabView(selection: selection) {
            ForEach(BrushTab.allCases, id: \.self) { tab in
                page(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(.white)
                    .background { backdrop(for: tab) }
                    .overlay(alignment: .bottom) {
                        if tab != .today {
                            // Let the lake tint the system material while fading scrolling
                            // text beneath the glyphs. Keep the whole bar interactive.
                            LinearGradient(
                                stops: [
                                    .init(color: light.deepWater.opacity(0), location: 0),
                                    .init(color: light.deepWater.opacity(0.65), location: 0.27),
                                    .init(color: light.deepWater.opacity(0.85), location: 1),
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                            .frame(height: vertical == .compact ? 75 : 102)
                            .ignoresSafeArea(.container, edges: .bottom)
                            .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .tabItem { Label(tab.label, systemImage: tab.icon) }
                    .tag(tab)
            }
        }
        .tint(store.tab == .today && store.showingWake ? layout.accent : Color.mist)
        .environment(\.artworkScrollActivity, artwork)
        .preferredColorScheme(bright ? .light : .dark)
        .disabled(store.checking)
        #if DEBUG && targetEnvironment(simulator) && !SCREEN_TIME
        .overlay {
            if TestScene.enabled && TestScene.env["BRUSH_TEST_DATA"] == "recapTest" {
                Button("Run private checks") {
                    Task { @MainActor in
                        do {
                            try await TestScene.checkRecap()
                            store.message = "Private checks passed"
                        } catch { store.message = error.localizedDescription }
                    }
                }.buttonStyle(.glass)
            }
            if TestScene.enabled && TestScene.env["BRUSH_TEST_DATA"] == "contracts" {
                Button("Run action checks") {
                    Task { @MainActor in
                        do {
                            try await TestScene.checkContracts()
                            store.message = "Action and reminder checks passed"
                        } catch { store.message = error.localizedDescription }
                    }
                }.buttonStyle(.glass)
            }
        }
        #endif
        .sheet(
            item: $state.sheet,
            onDismiss: {
                if let h = afterTimer {
                    afterTimer = nil
                    store.perform(h)
                }
            }
        ) { sheet in
            sheetContent(sheet).preferredColorScheme(.dark)
        }
        .fullScreenCover(item: $state.camera) { item in
            LiveCamera(selfie: item.selfie) { image in store.received(image, for: item) }.ignoresSafeArea()
        }
        .alert(
            "Off Pillow",
            isPresented: Binding(
                get: { !store.message.isEmpty },
                set: {
                    if !$0 {
                        store.message = ""
                        store.retake = nil
                    }
                })
        ) {
            if let retry = store.retake {
                Button("Retake photo") { store.perform(retry) }
                Button("Cancel", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: {
            Text(store.message)
        }
        .confirmationDialog(
            "Undo this check-in?",
            isPresented: Binding(
                get: { store.confirmUndo != nil },
                set: { if !$0 { store.confirmUndo = nil } }), titleVisibility: .visible,
            presenting: store.confirmUndo
        ) { h in
            Button("Undo", role: .destructive) { store.undo(h) }
        } message: { h in
            Text("This removes the check-in and its note. You’ll need to complete \(h.title) again.")
        }
        .sensoryFeedback(.success, trigger: store.finishedID) { _, id in haptics && id != nil }
        #if SCREEN_TIME
        .sheet(isPresented: $state.picking) { allowedApps }
        #else
        .onReceive(NotificationCenter.default.publisher(for: .brushRedirect)) { _ in store.redirect() }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .morningOpened)) { _ in store.handleReminderOpen() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) {
            _ in
            store.tick(force: true)
        }
        .task(id: phase) {
            guard phase == .active else { return }
            store.activate()
            while !Task.isCancelled {
                let wait = 60 - store.clock.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
                do { try await Task.sleep(for: .seconds(max(0.1, wait + 0.04))) } catch { return }
                store.tick()
            }
        }
        .environment(store)
        .fullScreenCover(isPresented: .constant(needsChoice)) { MirrorConsent().defaultAppStorage(Routine.prefs) }
        .modifier(WakeAlarmObserver(store: store))
        #if BRUSH_LIVE
        .onOpenURL { url in store.openTimerLink(url) }
        #endif
    }
    @ViewBuilder private func page(_ tab: BrushTab) -> some View {
        switch tab {
        case .today: Today(light: light)
        case .plan: Plan()
        case .stats: Statistics()
        case .history: History()
        }
    }

    private func backdrop(for tab: BrushTab) -> some View {
        ZStack {
            if tab == .today && store.showingWake {
                Bathroom(light: light, moving: motion && !reduce && store.tab == .today && store.sheet == nil && store.camera == nil, layout: layout)
            } else {
                Lake(light: light, moving: motion && tab == .today && store.tab == .today && store.sheet == nil && store.camera == nil)
            }
            if !store.bathroomFlow && bedroom && tab == .today && vertical != .compact, let h = store.wakeHabit, h.active,
                store.focus?.id == h.id
            {
                BedroomWindow(progress: morningStarted ? 1 : 0, light: light)
                    .animation(reduce || !motion ? nil : .easeInOut(duration: 1.1), value: morningStarted)
            }
            if vertical == .compact { Color.black.opacity(0.33).ignoresSafeArea() }
            if tab != .today {
                LinearGradient(
                    colors: [.black.opacity(0.09), .lakeInk.opacity(0.48), .black.opacity(0.18)],
                    startPoint: .top, endPoint: .bottom
                ).ignoresSafeArea()
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }

    @ViewBuilder private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .recap: MirrorRecap()
        case .whoop(let id):
            WHOOPSetup(id: id).presentationDetents([.fraction(0.78), .large]).presentationBackground(.ultraThinMaterial)
        case .edit(let item):
            Editor(draft: item, existing: store.list.contains { $0.id == item.id }) { replacement in
                try store.save(replacement, replacing: item)
            }
        case .wakePlan:
            if let p = store.morning ?? store.sorted.first.map({ MorningPlan(for: $0) }) {
                WakeSetup(initial: p, light: light)
            }
        case .checkpoint(let id):
            if let p = store.morning, p.habitID == id, let h = store.wakeHabit {
                FirstStopView(plan: p, habit: h, light: light, practice: false)
            }
        case .activity:
            #if !SCREEN_TIME
            AppDashboard(light: light)
            #else
            EmptyView()
            #endif
        case .settings:
            SettingsView(light: light)
        case .sky:
            SkyStudio(light: light)
        case .timer(let id):
            TimerView(id: id, light: light) { h in
                afterTimer = h
                store.sheet = nil
            }
        case .note(let visit):
            NoteView(visit: visit)
        case .explain:
            StatsGuide()
        case .redirects:
            #if !SCREEN_TIME
            AutomationHelp(habits: store.list)
            #else
            EmptyView()
            #endif
        }
    }
    #if SCREEN_TIME
    private var allowedApps: some View {
        @Bindable var state = store
        return NavigationStack {
            FamilyActivityPicker(selection: $state.selection).navigationTitle("Keep available")
                .safeAreaInset(edge: .bottom) {
                    Text(
                        "Choose individual apps only. Other restrictable apps and websites will be blocked at the next scheduled start until all due blocking routines are done."
                    ).font(.footnote).padding().background(.regularMaterial)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { store.picking = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { store.enableGate() }
                            .disabled(
                                store.selection.applicationTokens.isEmpty || !store.selection.categoryTokens.isEmpty
                                    || !store.selection.webDomainTokens.isEmpty)
                    }
                }
        }
    }
    #endif
}
