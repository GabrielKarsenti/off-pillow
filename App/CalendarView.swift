import SwiftUI

struct History: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let c = Calendar.current
    private var day: Date { store.pickedDay }
    private var first: Date { c.dateInterval(of: .month, for: day)!.start }
    private var shift: Int { (c.component(.weekday, from: first) + 5) % 7 }
    private var cells: Int { c.range(of: .day, in: .month, for: day)!.count + shift }
    private var rows: [Int: [Visit]] { store.journal.report(now: store.now, habitID: store.filterID).grouped }
    private var isToday: Bool { c.isDate(day, inSameDayAs: store.now) }
    private func plans(_ date: Date) -> [Habit] {
        guard c.compare(date, to: store.now, toGranularity: .day) != .orderedAscending else { return [] }
        return store.sorted.filter { h in
            h.active && (store.filterID == nil || store.filterID == h.id)
                && h.days.contains(c.component(.weekday, from: date)) && h.boundary(date) > store.now
        }
    }
    var body: some View {
        let days = rows
        let visits = days[LocalDay.key(day)] ?? []
        let upcoming = plans(day)
        #if !SCREEN_TIME
        let redirects = store.journal.report(now: day, days: 1, habitID: store.filterID).returns
        #endif
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    Heading(title: "History")
                    HabitFilter().frame(maxWidth: 176, alignment: .trailing)
                }.padding(.horizontal, 5)
                if let error = store.historyError {
                    Label(error, systemImage: "exclamationmark.triangle").font(.footnote).padding(15).panel()
                }
                VStack(spacing: 12) {
                    HStack(spacing: 7) {
                        Text(first.formatted(.dateTime.month(.wide).year())).font(.title3.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                        Spacer()
                        Button {
                            advance(-1)
                        } label: {
                            Image(systemName: "chevron.left").frame(width: 41, height: 42)
                        }
                        .accessibilityLabel("Previous month")
                        Button {
                            advance(1)
                        } label: {
                            Image(systemName: "chevron.right").frame(width: 41, height: 42)
                        }
                        .accessibilityLabel("Next month")
                    }.buttonStyle(.plain).font(.body.weight(.semibold))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 7) {
                        ForEach(0..<7, id: \.self) { i in
                            Text(c.veryShortStandaloneWeekdaySymbols[(i + 1) % 7])
                                .font(.caption.weight(.semibold)).opacity(0.65).padding(.bottom, 4)
                        }
                        ForEach(0..<cells, id: \.self) { i in
                            if i < shift {
                                Color.clear.frame(height: 35)
                            } else {
                                let date = first.addingDays(i - shift)
                                let entries = days[LocalDay.key(date)] ?? []
                                let planned = plans(date).count
                                let picked = c.isDate(day, inSameDayAs: date)
                                Button {
                                    store.pickedDay = date
                                } label: {
                                    DayMark(
                                        visits: entries, now: store.now, size: 34,
                                        highlight: c.isDate(date, inSameDayAs: store.now), selected: picked,
                                        label: "\(i-shift+1)", planned: planned
                                    )
                                    .frame(maxWidth: .infinity).frame(height: 35).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(
                                        "\(date.monthAndDay), \(planned > 0 && entries.isEmpty ? "Scheduled" : entries.statusText(at: store.now))"
                                    )
                                    .accessibilityAddTraits(picked ? .isSelected : [])
                            }
                        }
                    }
                    Divider().padding(.top, 4)
                    HStack(spacing: 14) {
                        legend("Done", .mist)
                        legend("Missed", .apricot)
                        legend("Scheduled", .white.opacity(0.75))
                        Spacer(minLength: 0)
                    }.padding(.vertical, 1)
                }.padding(.horizontal, 16).padding(.top, 9).padding(.bottom, 17)
                    .panel(29, shade: 0.27)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 45).onEnded { value in
                            if abs(value.translation.width) > abs(value.translation.height) * 1.5 {
                                advance(value.translation.width < 0 ? 1 : -1)
                            }
                        })
                HStack {
                    Text(isToday ? "Today" : day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.headline).shadow(color: .black.opacity(0.7), radius: 5)
                    Spacer()
                    if !isToday {
                        Button("Today") { store.pickedDay = store.now }.buttonStyle(.glass).controlSize(.small)
                    }
                }.padding(.horizontal, 6)
                VStack(alignment: .leading, spacing: 0) {
                    if visits.isEmpty && upcoming.isEmpty {
                        Text(emptyText).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                            .foregroundStyle(.white.opacity(0.87)).padding(.vertical, 20)
                    }
                    ForEach(visits) { v in
                        if v.id != visits.first?.id { Divider() }
                        record(v)
                    }
                    ForEach(upcoming) { h in
                        if !visits.isEmpty || h.id != upcoming.first?.id { Divider() }
                        HStack(spacing: 12) {
                            HabitGlyph(symbol: h.symbol, tint: h.color, size: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(h.title).font(.headline)
                                Text("Scheduled for \(h.minutes.asClock)").font(.subheadline).foregroundStyle(
                                    .secondary)
                            }
                            Spacer()
                            Image(systemName: "clock").foregroundStyle(.secondary)
                        }.padding(.vertical, 15)
                    }
                    #if !SCREEN_TIME
                    if redirects > 0 {
                        Divider()
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.branch").foregroundStyle(Color.accent(2))
                                .frame(width: 44)
                            Text(redirects == 1 ? "1 app redirect" : "\(redirects) app redirects")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                        }.padding(.vertical, 15).accessibilityElement(children: .combine)
                    }
                    #endif
                }.padding(.horizontal, 16).panel(25, shade: 0.22)
                if !store.journal.visits.isEmpty {
                    Button {
                        store.tab = .stats
                    } label: {
                        Label("View stats", systemImage: "chart.bar.fill").font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).frame(minHeight: 40)
                    }.buttonStyle(.glass)
                }
            }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
        }.scrollIndicators(.hidden).scrollBounceBehavior(
            .basedOnSize)
    }
    var emptyText: String {
        if let since = store.journal.since, day < c.startOfDay(for: since) {
            return "History starts on \(since.formatted(date:.abbreviated,time:.omitted))."
        }
        if day > store.now { return "Nothing scheduled for this day." }
        return "No routines recorded for this day."
    }
    func advance(_ count: Int) {
        withAnimation(reduce ? nil : .smooth(duration: 0.2)) {
            store.pickedDay = c.date(byAdding: .month, value: count, to: day) ?? store.now
        }
    }
    func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            if name == "Missed" {
                Circle().strokeBorder(color, lineWidth: 1.4).frame(width: 9, height: 9)
            } else {
                Circle().fill(color).frame(width: name == "Scheduled" ? 5 : 9)
            }
            Text(name).font(.caption).foregroundStyle(.white.opacity(0.84))
        }
    }
    func record(_ v: Visit) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 11) {
                HabitGlyph(symbol: v.symbol, tint: v.color, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(v.title).font(.headline)
                    if let clock = v.clock {
                        Label("Done at \(clock.asClock)", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.medium)).foregroundStyle(Color.mist)
                    } else {
                        Text(v.missed(store.now) ? "Missed" : "Due now").font(.subheadline.weight(.medium))
                            .foregroundStyle(v.missed(store.now) ? Color.apricot : .white)
                    }
                    Text(
                        "\(v.scheduled.asClock) · \(v.proof.rawValue)"
                            + (v.seconds > 0 ? " · \(v.seconds.durationText)" : "")
                    )
                    .font(.caption).foregroundStyle(.white.opacity(0.73))
                    if let result = v.metGoal {
                        Label(result ? "Met time goal" : "After time goal", systemImage: "flag.fill")
                            .font(.caption).foregroundStyle(result ? Color.mist : Color.apricot)
                    }
                }
                Spacer()
                if v.completed != nil {
                    Button {
                        store.sheet = .note(v)
                    } label: {
                        Image(systemName: "square.and.pencil").frame(width: 44, height: 44).background(
                            .white.opacity(0.11), in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel(v.note == nil ? "Add note" : "Edit note")
                } else if !v.missed(store.now), let h = store.list.first(where: { $0.id == v.habitID }) {
                    Button("Open") { store.show(h) }.buttonStyle(.glass)
                }
            }
            if let trace = v.morning {
                let kind = trace.travel ? "Travel walk" : trace.kind == .direct ? "Task" : trace.kind.label
                HStack(spacing: 6) {
                    Label("\(kind) · \(trace.first.timeOnly)", systemImage: trace.kind.icon)
                    if let answer = trace.answer { Text("· \(answer.text)") }
                }.font(.caption.weight(.medium)).foregroundStyle(Color.apricot)
            }
            if let note = v.note {
                Text(note).font(.subheadline).foregroundStyle(.white.opacity(0.9)).fixedSize(
                    horizontal: false, vertical: true
                )
                .padding(.leading, 4)
            }
        }.padding(.vertical, 16)
    }
}

struct NoteView: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let visit: Visit
    @State private var text: String
    @FocusState private var focus: Bool
    init(visit: Visit) {
        self.visit = visit
        _text = State(initialValue: visit.note ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Add a note about this check-in", text: $text, axis: .vertical)
                        .lineLimit(6...14).focused($focus).accessibilityIdentifier("checkInNote")
                        .onChange(of: text) { if text.count > 1000 { text = String(text.prefix(1000)) } }
                } header: {
                    Text("\(visit.title) · \(LocalDay.date(visit.day).monthAndDay)").textCase(nil)
                } footer: {
                    Text("Saved with this check-in. Notes aren’t included in CSV exports.")
                }
                if visit.note != nil {
                    Button("Remove note", role: .destructive) {
                        store.addNote("", to: visit)
                        dismiss()
                    }
                }
            }.navigationTitle(visit.note == nil ? "New note" : "Edit note").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            store.addNote(text, to: visit)
                            dismiss()
                        }
                    }
                }
                .onAppear { focus = true }
        }.interactiveDismissDisabled(text != (visit.note ?? ""))
    }
}
