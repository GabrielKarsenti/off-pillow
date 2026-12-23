import SwiftUI

enum PartOfDay: Int, CaseIterable {
    case morning, afternoon, evening, night
    var title: String {
        switch self {
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .night: "Night"
        }
    }
    var icon: String {
        switch self {
        case .morning: "sunrise.fill"
        case .afternoon: "sun.max.fill"
        case .evening: "sunset.fill"
        case .night: "moon.stars.fill"
        }
    }
    static func part(_ minutes: Int) -> PartOfDay {
        switch minutes / 60 {
        case 5...11: .morning
        case 12...16: .afternoon
        case 17...21: .evening
        default: .night
        }
    }
}

struct Plan: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var selection = 0
    #if DEBUG && targetEnvironment(simulator)
    init() {
        if TestScene.enabled, let raw = TestScene.env["BRUSH_TEST_FILTER"].flatMap(Int.init), (0...2).contains(raw)
        {
            _selection = State(initialValue: raw)
        }
    }
    #endif
    private var active: [Habit] { store.sorted.filter(\.active) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Heading(title: "Plan", caption: caption)
                    PillowGlassGroup {
                        HStack(spacing: 9) {
                            AddRoutineButton()
                            Button {
                                store.sheet = .settings
                            } label: {
                                Image(systemName: "gearshape.fill").circleButton()
                            }.buttonStyle(.plain).accessibilityLabel("Settings")
                        }
                    }
                }.padding(.horizontal, 5)
                Picker("Show routines", selection: $selection) {
                    Text("All").tag(0)
                    Text("Due now").tag(1)
                    Text("Paused").tag(2)
                }.pickerStyle(.segmented).accessibilityIdentifier("plan.filter")
                // The filter changes the list only. Keep both controls in place
                // even when the selected list is empty or the task is paused.
                WakePlanRow()
                if store.denied {
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Reminders are off in Settings", systemImage: "bell.slash")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(16).panel(22)
                    }.buttonStyle(.plain)
                }
                let shown = selection == 0 ? active : selection == 1 ? store.due : []
                let paused = store.sorted.filter { !$0.active }
                if shown.isEmpty && (selection == 1 || paused.isEmpty) {
                    VStack(alignment: .leading, spacing: 13) {
                        Text(
                            selection == 2
                                ? "No paused routines"
                                : selection == 1 ? "Nothing due right now" : "Create your first routine"
                        )
                        .font(.heading(25))
                        if selection == 0 {
                            PrimaryButton(label: "New routine", icon: "plus") { store.sheet = .edit(Habit()) }
                        } else {
                            Button("See all routines") { selection = 0 }.buttonStyle(.glass)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(18).panel()
                }
                ForEach(PartOfDay.allCases, id: \.self) { part in
                    let habits = shown.filter { PartOfDay.part($0.minutes) == part }
                    if !habits.isEmpty { section(part.title, icon: part.icon, habits: habits) }
                }
                if selection != 1 && !paused.isEmpty {
                    section("Paused", icon: "pause.circle.fill", habits: paused)
                }
                #if !SCREEN_TIME
                Button {
                    store.sheet = .redirects
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.branch").font(.title2).foregroundStyle(Color.mist)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("App redirects").font(.headline)
                            let n = active.filter(\.block).count
                            Text(n == 0 ? "No required routines" : "\(n) required routine\(n == 1 ? "" : "s")")
                                .font(.subheadline).foregroundStyle(.white.opacity(0.80))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.bold()).opacity(0.7)
                    }.padding(19).panel(25)
                }.buttonStyle(.plain)
                #endif
            }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 18)
        }.scrollIndicators(.hidden).scrollBounceBehavior(
            .basedOnSize)
    }
    var caption: String {
        let count = active.count
        let noun = count == 1 ? "routine" : "routines"
        return "\(count) active \(noun)"
    }
    func section(_ title: String, icon: String, habits: [Habit]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline).padding(.horizontal, 6)
                .shadow(color: .black.opacity(0.7), radius: 7, y: 2)
            VStack(spacing: 0) {
                ForEach(habits) { h in
                    if h.id != habits.first?.id { Divider().padding(.leading, 58) }
                    HStack(spacing: 5) {
                        Button {
                            store.show(h)
                        } label: {
                            HStack(spacing: 12) {
                                HabitGlyph(symbol: h.symbol, tint: h.color, size: 46)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(h.title).font(.headline).lineLimit(2)
                                    Text("\(h.minutes.asClock) · \(h.dayLabel)").font(.subheadline)
                                        .foregroundStyle(.white.opacity(0.83)).lineLimit(2)
                                    HStack(spacing: 6) {
                                        if h.active && store.upcoming.contains(where: { $0.id == h.id }) {
                                            Label("Later today", systemImage: "clock")
                                        } else if h.done(store.now) && h.active {
                                            Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(
                                                Color.mist)
                                        } else {
                                            Label(h.proof.rawValue, systemImage: h.proof.symbol)
                                        }
                                        if h.notify {
                                            Image(systemName: "bell.fill").accessibilityLabel("Reminder on")
                                        }
                                        if h.block {
                                            Image(systemName: "arrow.triangle.branch").accessibilityLabel(
                                                "Required")
                                        }
                                    }.font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.7))
                                }.multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Open \(h.title)")
                        Menu {
                            Button("Edit routine", systemImage: "pencil") { store.sheet = .edit(h) }
                            Button("Duplicate", systemImage: "plus.square.on.square") { store.duplicate(h) }
                            Button("View stats", systemImage: "chart.bar") {
                                store.filterID = h.id
                                store.tab = .stats
                            }
                            Button(
                                h.active ? "Pause routine" : "Resume routine",
                                systemImage: h.active ? "pause" : "play"
                            ) { store.toggleActive(h) }
                        } label: {
                            Image(systemName: "ellipsis").font(.body.bold()).frame(width: 44, height: 44)
                                .background(.white.opacity(0.11), in: Circle())
                        }.accessibilityLabel("Manage \(h.title)")
                    }.padding(.vertical, 15)
                }
            }.padding(.horizontal, 15).panel(shade: 0.22)
        }
    }
}
