import SwiftUI

struct WakeSetup: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MorningPlan
    @State private var editing: Habit?
    @State private var rehearsing = false
    @State private var pairing = false
    @State private var saving = false
    @State private var problem: String?
    @FocusState private var naming: Bool
    let light: Light

    init(initial: MorningPlan, light: Light) {
        _draft = State(initialValue: initial)
        self.light = light
    }
    private var current: Habit? { store.sorted.first { $0.id == draft.habitID } }
    private var valid: Bool { draft.ready && current?.active == true && !saving && !store.changingAlarm }
    private var sky: Light {
        Light(
            minute: current?.minutes ?? 360, sunrise: light.sunrise, sunset: light.sunset,
            tint: current?.color ?? light.tint, coast: light.coast)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let h = current {
                        schedule(h)
                        steps
                        if draft.ready {
                            Button {
                                naming = false
                                rehearsing = true
                            } label: {
                                Label("Try the route", systemImage: "play.fill").font(.headline).frame(
                                    maxWidth: .infinity, minHeight: 44)
                            }.buttonStyle(.glass).accessibilityIdentifier("wake.try")
                        }
                        check
                        if h.active && h.block {
                            #if SCREEN_TIME
                            Text("App access follows this task’s blocking settings.").font(.footnote)
                            #else
                            Text(
                                "Your app redirects keep checking required tasks until you finish. Stopping an alarm or rehearsing won’t complete a task."
                            )
                            .font(.footnote).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 5)
                            #endif
                        } else if h.active {
                            Label(
                                "This task is optional. Edit it to require it for app access.",
                                systemImage: "info.circle"
                            )
                            .font(.subheadline).foregroundStyle(Color.apricot)
                        }
                    } else {
                        Text("Choose an active task.").font(.headline)
                        taskPicker
                    }
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
            }.scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
                .background {
                    ZStack {
                        Lake(light: sky, moving: false)
                        Color.lakeInk.opacity(0.46).ignoresSafeArea()
                    }
                }.navigationTitle("Wake plan").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                    ToolbarItem(placement: .confirmationAction) {
                        if saving {
                            ProgressView()
                        } else {
                            Button("Save") { save() }.disabled(!valid).accessibilityIdentifier("wake.save")
                        }
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { naming = false }
                    }
                }
                .interactiveDismissDisabled(saving)
                .disabled(saving)
                .sheet(item: $editing) { h in
                    Editor(draft: h, existing: true) { replacement in
                        try store.save(replacement, replacing: h)
                        if replacement == nil {
                            if let other = store.morning ?? store.sorted.first.map({ MorningPlan(for: $0) }) {
                                draft = other
                            } else {
                                dismiss()
                            }
                        }
                    }
                }
                .sheet(isPresented: $rehearsing) {
                    if let h = current { FirstStopView(plan: draft, habit: h, light: sky, practice: true) }
                }
                .sheet(isPresented: $pairing) {
                    CodeScan(pairing: true) { payload in
                        guard let marker = PairedMarker(payload: payload) else { return false }
                        draft.marker = marker
                        return true
                    }
                }
                .alert(
                    "Check your wake plan",
                    isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
                ) {
                    Button("OK") { problem = nil }
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Settings", destination: url)
                    }
                } message: {
                    Text(problem ?? "")
                }
        }
    }
    private func save() {
        guard valid else { return }
        naming = false
        saving = true
        draft.destination = draft.destination.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.method != .scan { draft.marker = nil }
        Task { @MainActor in
            defer { saving = false }
            do {
                try await store.applyMorning(draft)
                dismiss()
            } catch { problem = error.localizedDescription }
        }
    }
    private var taskPicker: some View {
        Menu {
            ForEach(store.sorted) { h in
                Button {
                    guard draft.habitID != h.id else { return }
                    draft.habitID = h.id
                    draft.destination = MorningPlan(for: h).destination
                    if h.isBathroomMirror { draft.goal = nil }
                } label: {
                    Label(
                        h.active ? h.title : "\(h.title) · paused",
                        systemImage: h.id == draft.habitID ? "checkmark" : h.symbol)
                }
            }
        } label: {
            HStack {
                if let h = current { HabitGlyph(symbol: h.symbol, tint: h.color, size: 39) }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Finish with").font(.caption).foregroundStyle(.secondary)
                    Text(current?.title ?? "Choose task").font(.body.weight(.semibold)).multilineTextAlignment(
                        .leading)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.subheadline.bold())
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Choose morning task")
    }
    private func schedule(_ h: Habit) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Button {
                editing = h
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(h.minutes.asClock).font(.numeral(40)).tracking(-1.8).lineLimit(1).minimumScaleFactor(
                            0.65)
                        Text(h.dayLabel).font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    Label("Edit", systemImage: "calendar").font(.subheadline.weight(.semibold)).padding(
                        .horizontal, 14
                    ).frame(minHeight: 44).glassEffect(.regular.interactive())
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Edit time, days and task")
            if h.isWakeCheck {
                Text("Instagram and TikTok stay available from midnight until \(h.minutes.asClock). Then finish both wake checks to reopen them, even with the alarm sound off.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.82))
            }
            Divider()
            taskPicker
            Divider()
            Toggle(isOn: $draft.alarm) {
                Label("Wake alarm", systemImage: "alarm.fill").font(.headline)
            }.tint(.mint)
            if draft.alarm && h.isBathroomMirror {
                Label("No snooze", systemImage: "alarm.waves.left.and.right.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.mist)
                Text("Open Off Pillow to silence the alarm. Your iPhone vibrates while the app is open until the mirror photo passes. WHOOP can wait.")
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Text("iOS keeps a Stop button. For maximum volume, drag Settings → Sounds & Haptics → Ringtone and Alerts all the way up. This changes other alerts too.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
            if !h.active {
                Text("This task is paused. Edit it to resume or choose an active task.").foregroundStyle(
                    Color.apricot
                ).font(.subheadline)
            } else if let issue = store.alarmProblem, draft.alarm {
                Text(issue).font(.subheadline).foregroundStyle(Color.apricot)
            } else {
                Text(
                    draft.alarm
                        ? "Save to schedule an iPhone alarm on these days. It replaces the start reminder for this task."
                        : h.notify
                            ? "Reminder only. Switch on the alarm if you want Off Pillow to ring."
                            : "No start reminder or alarm. Your check still resets on schedule."
                )
                .font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
        }.padding(18).panel(28, shade: 0.24)
    }
    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("First stop").font(.heading(26)).tracking(-0.6)
            Picker("First stop", selection: $draft.method) {
                ForEach(FirstStop.allCases) { item in Text(item.label).tag(item) }
            }.pickerStyle(.segmented).accessibilityIdentifier("wake.method")
            HStack(spacing: 10) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(Color.apricot)
                TextField("Where will you go?", text: $draft.destination).submitLabel(.done).focused($naming)
                    .accessibilityLabel("Destination").onChange(of: draft.destination) {
                        if draft.destination.count > 48 { draft.destination = String(draft.destination.prefix(48)) }
                    }
                Image(systemName: "pencil").font(.footnote).foregroundStyle(.secondary).accessibilityHidden(true)
            }.padding(.horizontal, 14).frame(minHeight: 46).background(
                .black.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
            switch draft.method {
            case .direct:
                Text("Go straight to the task. Try Walk or Scan to add a reason to leave the bed first.").font(
                    .subheadline
                ).foregroundStyle(.white.opacity(0.85))
            case .walk:
                Stepper("\(draft.steps) steps", value: $draft.steps, in: 5...200, step: 5).font(.headline)
                Text("Start from bed and carry your iPhone. Try the distance once before tomorrow morning.").font(
                    .footnote
                ).foregroundStyle(.white.opacity(0.85))
            case .scan:
                if draft.marker != nil {
                    Label("Code paired", systemImage: "checkmark.circle.fill").foregroundStyle(Color.mist)
                }
                Button(
                    draft.marker == nil ? "Pair a code" : "Pair a different code", systemImage: "barcode.viewfinder"
                ) {
                    naming = false
                    pairing = true
                }.buttonStyle(.glass)
                Text(
                    "Use a barcode or QR code you leave there. When you travel, a 20-step walk can stand in for the scan."
                ).font(.footnote).foregroundStyle(.white.opacity(0.85))
            }
        }.padding(18).panel(28, shade: 0.24)
    }
    private var check: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("After you get up").font(.heading(26)).tracking(-0.6)
            if let h = current, h.isBathroomMirror {
                Label("No deadline", systemImage: "sunrise.fill").font(.headline)
                Text(
                    "Take your mirror photo from \(h.minutes.asClock) onward. One photo covers the rest of the day."
                )
                .font(.subheadline).foregroundStyle(.white.opacity(0.86))
            } else {
                HStack {
                    Label("First check within", systemImage: "flag.fill")
                    Spacer()
                    Picker("First check within", selection: $draft.goal) {
                        Text("Off").tag(nil as Int?)
                        ForEach([5, 10, 15, 20, 30, 45, 60, 90, 120], id: \.self) { value in
                            Text("\(value) min").tag(Optional(value))
                        }
                    }.pickerStyle(.menu).labelsHidden()
                }.font(.subheadline.weight(.semibold))
                Text("This optional goal only affects your statistics.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
            Divider().padding(.vertical, 4)
            HStack {
                Label("Still up?", systemImage: "bell")
                Spacer()
                Picker("Still up?", selection: $draft.followUp) {
                    Text("Off").tag(0)
                    ForEach([5, 10, 15, 20, 30, 60], id: \.self) { value in Text("In \(value) min").tag(value) }
                }.pickerStyle(.menu).labelsHidden()
            }.font(.subheadline.weight(.semibold))
            Text("A quiet check after you finish. Answer once to track how often you head back to bed.")
                .font(.footnote).foregroundStyle(.white.opacity(0.8))
            if draft.followUp > 0 && store.alertStatus == .denied {
                Text("Notifications are off. You can still answer on Wake.").font(.footnote).foregroundStyle(
                    Color.apricot)
            }
        }.padding(18).panel(28, shade: 0.2)
    }
}
