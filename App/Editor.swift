import SwiftUI

struct Editor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: Habit
    let existing: Bool
    var save: (Habit?) throws -> Void
    @State private var deleting = false
    @State private var picking = false
    @State private var error = ""
    @State private var original: Habit?
    @State private var discard = false
    @FocusState private var naming: Bool

    static let templates: [Habit] = [
        .bathroomMirror,
        .whoopJournal,
        .brushing,
        Habit(
            title: "Open the curtains", symbol: "sun.max.fill", color: 5, hour: 6,
            evidence: "Show the open curtains or blinds with a window visible."),
        Habit(
            title: "Make coffee", symbol: "cup.and.saucer.fill", color: 1, hour: 7,
            evidence: "Show a mug with coffee or a coffee maker brewing."),
        Habit(title: "Get dressed", symbol: "tshirt.fill", color: 2, hour: 7, proof: .manual),
        Habit(title: "Wash your face", symbol: "shower.fill", color: 3, hour: 6, proof: .manual),
        Habit(title: "Drink water", symbol: "drop.fill", color: 3, hour: 8, proof: .manual),
        Habit(
            title: "Make the bed", symbol: "bed.double.fill", color: 1, hour: 7,
            evidence: "A made bed with the blanket pulled up and pillows arranged."),
        Habit(title: "Read", symbol: "book.fill", color: 2, hour: 21, proof: .timer, duration: 1200),
        Habit(title: "Go for a walk", symbol: "figure.walk", color: 0, hour: 12, proof: .timer, duration: 900),
        Habit(title: "Stretch", symbol: "figure.cooldown", color: 4, hour: 8, proof: .timer, duration: 300),
        Habit(
            title: "Study", symbol: "pencil.and.ruler.fill", color: 5, hour: 16, days: Set(2...6), proof: .timer,
            duration: 1500),
        Habit(title: "Floss", symbol: "mouth.fill", color: 3, hour: 21, proof: .manual),
        Habit(title: "Water the plants", symbol: "leaf.fill", color: 0, hour: 9, days: [1, 4], proof: .manual),
        Habit(title: "Write in my journal", symbol: "pencil", color: 2, hour: 22, proof: .manual),
    ]
    private let symbols = [
        Habit.mirrorSymbol,
        "mouth.fill", "bed.double.fill", "drop.fill", "book.fill", "figure.run", "leaf.fill",
        "cup.and.saucer.fill", "sun.max.fill", "dumbbell.fill", "pencil", "fork.knife", "heart.fill",
        "music.note", "laptopcomputer", "sparkle", "moon.fill", "figure.walk", "figure.cooldown",
        "pencil.and.ruler.fill", "bicycle", "shower.fill", "basket.fill", "dog.fill", "tshirt.fill", "carrot.fill",
        "backpack.fill", "camera.fill", "paintpalette.fill", "figure.yoga", "brain", "suitcase.fill",
        "house.fill", "headphones", "gamecontroller.fill", "tennisball.fill", "phone.fill", "star.fill",
    ]
    private let colors = ["Forest", "Sunset", "Iris", "Ocean", "Rose", "Honey"]
    private var changed: Bool { original.map { $0 != draft } ?? false }
    private var valid: Bool {
        !draft.days.isEmpty && !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if !existing && !naming { presets }
                Section {
                    HStack(spacing: 12) {
                        Button {
                            picking = true
                        } label: {
                            HabitGlyph(symbol: draft.symbol, tint: draft.color, size: 48)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "pencil.circle.fill").font(.body).symbolRenderingMode(
                                        .palette
                                    )
                                    .foregroundStyle(Color.lakeInk, Color.pearl)
                                }
                        }.buttonStyle(.plain).accessibilityLabel("Choose symbol")
                        TextField("Routine name", text: $draft.title)
                            .font(.headline).submitLabel(.done).accessibilityIdentifier("routineName").focused(
                                $naming)
                    }
                    HStack(spacing: 6) {
                        ForEach(colors.indices, id: \.self) { i in
                            Button {
                                draft.color = i
                            } label: {
                                Circle().fill(Color.accent(i)).frame(width: 32, height: 32)
                                    .overlay {
                                        if draft.color == i {
                                            Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(
                                                Color.lakeInk)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(colors[i]).accessibilityAddTraits(
                                draft.color == i ? .isSelected : [])
                        }
                    }
                } footer: {
                    Text("The color tints your icon and landscape.")
                }
                proof
                schedule
                if existing {
                    Section {
                        Button("Delete routine", role: .destructive) { deleting = true }
                            .confirmationDialog(
                                "Delete this routine?", isPresented: $deleting, titleVisibility: .visible
                            ) {
                                Button("Delete", role: .destructive) { commit(nil) }
                            } message: {
                                Text("Previous check-ins will stay in History.")
                            }
                    }
                }
            }.navigationTitle(existing ? "Edit routine" : "New routine").navigationBarTitleDisplayMode(.inline)
                .onAppear { if original == nil { original = draft } }
                .onChange(of: draft.proof) { naming = false }
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { if changed { discard = true } else { dismiss() } }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", systemImage: "checkmark") { commit(draft) }.disabled(!valid)
                    }
                }
                .confirmationDialog("Discard changes?", isPresented: $discard, titleVisibility: .visible) {
                    Button("Discard changes", role: .destructive) { dismiss() }
                }
                .alert(
                    "Couldn’t save", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })
                ) {
                    Button("OK") {}
                } message: {
                    Text(error)
                }
                .sheet(isPresented: $picking) { symbolPicker }
        }.interactiveDismissDisabled(changed)
    }
    var presets: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Self.templates) { item in
                        Button {
                            let id = draft.id
                            draft = item
                            draft.id = id
                        } label: {
                            HStack(spacing: 7) {
                                HabitGlyph(symbol: item.symbol, tint: item.color, size: 32)
                                Text(item.title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                            }.padding(.trailing, 9).padding(.leading, 3).padding(.vertical, 3)
                        }.buttonStyle(.glass)
                    }
                }.padding(.horizontal, 3).padding(.vertical, 7)
            }
        } header: {
            Text("Start with a preset").textCase(nil)
        }
        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
    }
    var proof: some View {
        Section("How to finish") {
            Picker("Proof", selection: $draft.proof) {
                ForEach(Proof.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
            }.pickerStyle(.segmented)
            switch draft.proof {
            case .whoop:
                Text("Verify a saved entry for the day before your morning reset. Off Pillow checks the screenshot on this iPhone and discards it.")
                    .font(.footnote).foregroundStyle(.secondary)
            case .photo:
                Picker("Photo check", selection: $draft.photoRule) {
                    Text("Custom").tag(nil as PhotoRule?)
                    Text("Bathroom mirror").tag(Optional(PhotoRule.bathroomMirror))
                }
                if draft.isBathroomMirror {
                    Label("Back camera", systemImage: "camera")
                    Text(draft.photoInstructions).font(.subheadline)
                    Text("Take the photo in private. Only verified frames you opt in to keep are saved on this iPhone.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    TextField("What should be visible in the photo?", text: $draft.evidence, axis: .vertical)
                        .lineLimit(2...6).accessibilityIdentifier("evidence")
                    Picker("Camera", selection: $draft.selfie) {
                        Text("Front").tag(true)
                        Text("Back").tag(false)
                    }
                    Toggle(
                        draft.symbol == "mouth.fill" ? "Brushing guide" : "Optional timer",
                        isOn: Binding(get: { draft.hasGuide }, set: { draft.guided = $0 }))
                    if draft.hasGuide { duration }
                    Text(
                        "A live photo is required even after a timer. Leave the description blank to use the routine name."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
            case .timer:
                duration
                Text("Pause or resume anytime, then check in when the timer ends.")
                    .font(.footnote).foregroundStyle(.secondary)
            case .manual:
                Text("Tap once to mark this routine complete.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
    var duration: some View {
        VStack(alignment: .leading, spacing: 11) {
            Stepper(
                "Duration · \(draft.duration.durationText)", value: $draft.duration, in: 15...14400,
                step: draft.duration > 300 ? 60 : 15)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach([30, 60, 120, 180, 300, 600, 900, 1200, 1500, 1800, 2700, 3600], id: \.self) { time in
                        Button {
                            draft.duration = time
                        } label: {
                            Text(time.durationText).font(.caption.weight(.semibold)).padding(.horizontal, 12).frame(
                                height: 35
                            )
                            .background(time == draft.duration ? Color.mist : .white.opacity(0.09), in: Capsule())
                            .foregroundStyle(time == draft.duration ? Color.lakeInk : .white)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
    var schedule: some View {
        Section {
            DatePicker(
                "Start time",
                selection: Binding(
                    get: { draft.boundary(.now) },
                    set: {
                        draft.hour = Calendar.current.component(.hour, from: $0)
                        draft.minute = Calendar.current.component(.minute, from: $0)
                    }), displayedComponents: .hourAndMinute)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Repeat")
                    Spacer()
                    Menu {
                        Button("Every day") { draft.days = Set(1...7) }
                        Button("Weekdays") { draft.days = Set(2...6) }
                        Button("Weekends") { draft.days = [1, 7] }
                    } label: {
                        HStack(spacing: 6) {
                            Text(draft.days.isEmpty ? "Choose days" : draft.dayLabel)
                            Image(systemName: "chevron.down").font(.caption.bold())
                        }.font(.subheadline)
                    }
                }
                HStack(spacing: 5) {
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                        let selected = draft.days.contains(day)
                        Button {
                            if selected { draft.days.remove(day) } else { draft.days.insert(day) }
                        } label: {
                            Text(Calendar.current.veryShortWeekdaySymbols[day - 1]).font(.subheadline.bold())
                                .frame(maxWidth: .infinity).frame(height: 38)
                                .foregroundStyle(selected ? Color.lakeInk : .white)
                                .background(
                                    selected ? Color.accent(draft.color) : Color.secondary.opacity(0.14),
                                    in: Capsule())
                        }.buttonStyle(.plain).accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }.padding(.vertical, 4)
            Toggle("Remind me", isOn: $draft.notify)
            if !draft.isBathroomMirror && draft.proof != .whoop {
                Picker("Finish within", selection: $draft.goalMinutes) {
                    Text("No goal").tag(nil as Int?)
                    ForEach([10, 15, 30, 45, 60, 90, 120, 180, 240, 360, 480, 720], id: \.self) { minutes in
                        Text((minutes * 60).durationText).tag(Optional(minutes))
                    }
                }
                if draft.goalMinutes != nil {
                    Text("Time goals appear in Stats. Every completed check-in counts.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if existing { Toggle("Active", isOn: $draft.active) }
            #if SCREEN_TIME
            Toggle("Block apps until complete", isOn: $draft.block)
            #else
            Toggle("Require for app redirects", isOn: $draft.block)
            #endif
        } header: {
            Text("Schedule")
        } footer: {
            if draft.isWakeCheck {
                Text("Wake checks share this time and these days. Instagram and TikTok stay available from midnight until the start time.")
            } else if draft.active && !draft.days.isEmpty {
                Text(
                    "Next reset \(draft.next(.now).formatted(date:.abbreviated,time:.shortened)). New and rescheduled routines become required at the next start."
                )
            }
        }
    }
    var symbolPicker: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 50), spacing: 12)], spacing: 14) {
                    ForEach(symbols, id: \.self) { icon in
                        Button {
                            draft.symbol = icon
                            picking = false
                        } label: {
                            HabitGlyph(symbol: icon, tint: draft.color, size: 48).overlay {
                                if draft.symbol == icon {
                                    Circle().stroke(Color.accent(draft.color), lineWidth: 2.1)
                                }
                            }
                        }.buttonStyle(.plain).accessibilityLabel(
                            icon == "mouth.fill"
                                ? "Toothbrush"
                                : icon.replacingOccurrences(of: ".fill", with: "").replacingOccurrences(
                                    of: ".", with: " "))
                    }
                }.padding(20)
            }.navigationTitle("Choose a symbol").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { picking = false } } }
        }.presentationDetents([.medium, .large])
    }
    func commit(_ item: Habit?) {
        do {
            try save(item)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
