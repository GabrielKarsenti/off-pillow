#if !SCREEN_TIME
import SwiftUI

extension TrackedApp {
    fileprivate var swatch: Color {
        switch self {
        case .instagram: Color(rgb: 0xFFB4D8)
        case .tiktok: Color.mist
        case .youtube: Color(rgb: 0xFFAB8F)
        }
    }
}
private func averageLength(_ seconds: Int?) -> String {
    guard let s = seconds else { return "—" }
    guard (60..<600).contains(s), s % 60 != 0 else { return elapsed(s) }
    return "\(s/60)m \(s%60)s"
}
private func elapsed(_ seconds: Int?) -> String {
    guard let s = seconds else { return "—" }
    if s < 1 { return "<1s" }
    if s < 60 { return "\(s)s" }
    let m = s / 60
    return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m/60)h" : "\(m/60)h \(m%60)m"
}

struct AppDashboard: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("pauseAppInsights") private var paused = false
    @AppStorage("activityWriteFailed") private var writeFailed = false
    @State private var range = 1
    @State private var reader = ActivityReader()
    @State private var snapshot: AppPeriods?
    @State private var revision = 0
    @State private var failed = false
    @State private var deleting = false
    @State private var showSetup = false
    @State private var viewOpens = false
    let light: Light

    var body: some View {
        let report = snapshot?[range] ?? AppReport([], through: store.now, days: range)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Picker("Activity range", selection: $range) {
                        Text("Today").tag(1)
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                    }.pickerStyle(.segmented).accessibilityIdentifier("activity.range")
                    if failed || writeFailed {
                        Label(
                            "Some app activity couldn’t be saved or loaded. Redirects still work.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.subheadline).foregroundStyle(Color.apricot).padding(15).panel(20)
                        Button("Try again") { reload() }.buttonStyle(.glass)
                    }
                    if paused {
                        Label("Recording paused. Required routines still redirect.", systemImage: "pause.circle")
                            .font(.subheadline.weight(.medium)).padding(15).panel(20)
                    }
                    if let snapshot {
                        if report.earliest == nil {
                            introduction
                        } else {
                            overview(report)
                            HourChart(report: report).id(range)
                            mornings(report)
                            weeks(snapshot)
                        }
                        connections(report)
                    } else if !failed {
                        ProgressView("Reading activity…").frame(maxWidth: .infinity).padding(.vertical, 36)
                    }
                    privacy
                }.padding(.horizontal, 16).padding(.vertical, 10)
            }.scrollIndicators(.hidden)
                .background {
                    ZStack {
                        Lake(light: light, moving: false)
                        Color.lakeInk.opacity(0.57).ignoresSafeArea()
                    }
                }
                .navigationTitle("App activity").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Setup", systemImage: "questionmark") { showSetup = true }
                    }
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
                .sheet(isPresented: $showSetup) { AppConnectionHelp() }
                .navigationDestination(isPresented: $viewOpens) { SessionList(report: report) }
                .task(id: revision) { await refresh(revision) }
                .onChange(of: phase) { if phase == .active { reload() } }
                .onChange(of: store.now) { reload() }
                .onReceive(NotificationCenter.default.publisher(for: .activityChanged)) { _ in reload() }
                .confirmationDialog(
                    "Delete all recorded app opens and closes?", isPresented: $deleting, titleVisibility: .visible
                ) {
                    Button("Delete recorded events", role: .destructive) {
                        do {
                            try AppLedger().clear(now: store.clock)
                            writeFailed = false
                            snapshot = nil
                            reload()
                        } catch { failed = true }
                    }
                } message: {
                    Text(
                        "This keeps your routines, check-ins and anonymous redirect totals. Shortcuts will still run."
                    )
                }
        }
    }

    private func reload() { revision += 1 }

    private func refresh(_ version: Int) async {
        do {
            let update = try await reader.read(through: store.clock)
            // Deletion and new signals invalidate earlier in-flight reads.
            guard !Task.isCancelled, revision == version else { return }
            snapshot = update
            failed = false
        } catch {
            guard !Task.isCancelled, revision == version else { return }
            failed = true
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 15) {
            Image(systemName: "sun.horizon.fill").font(.title).foregroundStyle(Color.apricot)
            Text("What do you reach for first?").font(.heading(32)).tracking(-0.85)
            Text(
                "Your current routine check doesn’t say which app opened. Connect a named action to see morning attempts, opens and estimated time."
            )
            .font(.subheadline).foregroundStyle(.white.opacity(0.87))
            PrimaryButton(label: "Connect with Shortcuts", icon: "arrow.triangle.branch") { showSetup = true }
        }.padding(21).panel(29, shade: 0.27)
    }
    private func overview(_ report: AppReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(report.totalOpens.formatted()).font(.numeral(47)).tracking(-2)
                Text(report.totalOpens == 1 ? "open" : "opens").font(.heading(24))
                Spacer(minLength: 6)
                if report.attempts > 0 {
                    Text("\(report.attempts) before a check").font(.caption.bold()).foregroundStyle(Color.apricot)
                        .multilineTextAlignment(.trailing)
                }
            }
            if report.mostOpened.count == 1, let most = report.mostOpened.first {
                Label("\(most.name) opened most often", systemImage: "arrow.up.right").font(
                    .subheadline.weight(.medium)
                ).foregroundStyle(most.swatch)
            }
            if type.isAccessibilitySize {
                ForEach(report.rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.app.name).font(.headline).foregroundStyle(row.app.swatch)
                        Text(
                            row.hasOpenAction
                                ? "\(row.opens) opens · \(row.attempts) attempts" : "No opens received")
                        Text("Estimated time  \(elapsed(row.estimated))")
                    }.font(.subheadline)
                }
            } else {
                Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 13) {
                    GridRow {
                        Text("App").gridColumnAlignment(.leading)
                        Text("Opens")
                        Text("Est. time")
                        Text("Attempts")
                    }.font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.72))
                    Divider()
                    ForEach(report.rows) { row in
                        GridRow {
                            HStack(spacing: 6) {
                                Circle().fill(row.app.swatch).frame(width: 8, height: 8)
                                Text(row.app.name)
                                Spacer(minLength: 0)
                            }
                            Text(row.hasOpenAction ? row.opens.formatted() : "—")
                            Text(elapsed(row.estimated))
                            Text(row.hasOpenAction ? row.attempts.formatted() : "—")
                        }.font(.subheadline.weight(.semibold)).monospacedDigit()
                            .accessibilityElement(children: .combine)
                    }
                }.lineLimit(1).minimumScaleFactor(0.73)
            }
            Divider()
            HStack(spacing: 20) {
                metric("Estimated time", elapsed(report.estimated))
                metric("Avg. session", averageLength(report.average))
            }
            Text(
                "Attempts are opens while a required task was due. An attempt may show the app briefly. A dash means there’s no matching data."
            )
            .font(.footnote).foregroundStyle(.white.opacity(0.82))
            if report.unpaired > 0 {
                Text(
                    "\(report.unpaired) unmatched \(report.unpaired == 1 ? "open" : "opens") left out of estimated time."
                ).font(.footnote).foregroundStyle(Color.apricot)
            }
            if !report.entries.isEmpty {
                Button {
                    viewOpens = true
                } label: {
                    HStack {
                        Label("Review opens", systemImage: "clock.arrow.circlepath")
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.bold())
                    }.font(.subheadline.weight(.semibold)).frame(minHeight: 42).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color.mist).accessibilityLabel("Review opens")
            }
        }.padding(19).panel(27, shade: 0.26)
    }
    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.numeral(23)).minimumScaleFactor(0.75)
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.79))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func mornings(_ report: AppReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("First reach").font(.headline)
            Text("The first recorded open each morning, from 4 AM to noon.").font(.footnote).foregroundStyle(
                .white.opacity(0.79))
            let order = report.morningOrder(in: store.journal.visits)
            if order.observed > 0 {
                Text("Task first · \(order.finishedFirst) of \(order.observed)").font(.heading(25)).foregroundStyle(
                    Color.mist)
                Text(
                    "Mornings you finished your wake task before the first recorded open. Only days with both events count."
                )
                .font(.footnote).foregroundStyle(.white.opacity(0.83))
                Divider()
            }
            if report.firstByMorning.isEmpty { Text("No morning opens recorded.").font(.subheadline) }
            ForEach(report.firstByMorning.prefix(7), id: \.time) { item in
                HStack {
                    Text(item.time.monthAndDay).foregroundStyle(.white.opacity(0.79)).frame(
                        minWidth: 50, alignment: .leading)
                    Text(item.app.name).foregroundStyle(item.app.swatch)
                    Spacer()
                    if item.kind == .redirected {
                        Image(systemName: "arrow.uturn.backward").foregroundStyle(Color.apricot).accessibilityLabel(
                            "Before a check")
                    }
                    Text(item.time.timeOnly).monospacedDigit()
                }.font(.subheadline.weight(.medium)).accessibilityElement(children: .combine)
            }
            if report.firstByMorning.count > 7 {
                DisclosureGroup("Earlier mornings") {
                    ForEach(report.firstByMorning.dropFirst(7), id: \.time) { item in
                        Text("\(item.time.monthAndDay) · \(item.app.name) · \(item.time.timeOnly)").font(
                            .subheadline
                        ).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }.padding(19).panel(26)
    }
    private func weeks(_ snapshot: AppPeriods) -> some View {
        let refreshTime = snapshot.through
        let recent = snapshot.week
        let previous = snapshot.previous
        let start = Calendar.current.startOfDay(for: refreshTime.addingDays(-13))
        let enough = (recent.earliest ?? .distantFuture) < start.addingDays(1)
        let change = recent.totalOpens - previous.totalOpens
        return VStack(alignment: .leading, spacing: 10) {
            Text("Week over week").font(.headline)
            if enough {
                Text(change == 0 ? "Same number of opens" : "\(abs(change)) \(change > 0 ? "more" : "fewer") opens")
                    .font(.heading(26))
                HStack {
                    metric("Last 7 days", "\(recent.totalOpens)  ·  \(elapsed(recent.estimated))")
                    metric("Previous 7 days", "\(previous.totalOpens)  ·  \(elapsed(previous.estimated))")
                }
                Text(
                    "Recorded opens and estimated time through \(refreshTime.timeOnly) on each final day. Missing triggers can change the comparison."
                )
                .font(.footnote).foregroundStyle(.white.opacity(0.79))
            } else {
                Text("After 14 days, compare opens and estimated time at this point each week.").font(.subheadline)
                    .foregroundStyle(.white.opacity(0.79))
            }
        }.padding(19).panel(26)
    }
    private func connections(_ report: AppReport) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Signals received").font(.headline)
            ForEach(report.rows) { row in
                HStack {
                    Text(row.app.name).font(.subheadline.weight(.medium))
                    Spacer()
                    signal("Open", row.hasOpenAction)
                    signal("Close", row.hasCloseAction)
                }
            }
            if let last = report.latest {
                let what =
                    last.kind == .closed ? "closed" : last.kind == .redirected ? "redirect requested" : "opened"
                Text("Last signal · \(last.app.name) \(what) · \(last.time.monthAndDay), \(last.time.timeOnly)")
                    .font(.footnote)
            }
            Text(
                "A check means a signal arrived in the last 35 days. Only Shortcuts can show whether a trigger is enabled."
            )
            .font(.footnote).foregroundStyle(.white.opacity(0.79))
            Button("Shortcuts setup", systemImage: "arrow.triangle.branch") { showSetup = true }.buttonStyle(.glass)
        }.padding(19).panel(26)
    }
    private func signal(_ name: String, _ seen: Bool) -> some View {
        Label(name, systemImage: seen ? "checkmark.circle.fill" : "circle")
            .font(.caption.weight(.medium)).foregroundStyle(seen ? Color.mist : Color.white.opacity(0.65))
            .accessibilityLabel("\(name) \(seen ? "received" : "not received")")
    }
    private var privacy: some View {
        VStack(alignment: .leading, spacing: 13) {
            Toggle(
                "Record app activity",
                isOn: Binding(
                    get: { !paused },
                    set: { enabled in
                        if !enabled, let last = snapshot?.month.latest, last.kind == .opened {
                            AppSignals.log(AppEvent(last.app, .pause, at: store.clock))
                        }
                        paused = !enabled
                    })
            ).tint(.mint).font(.headline)
            Text(
                "Your iPhone stores the app, event and time locally. Older entries are removed on the next read or write after 35 days. Pausing keeps routine checks working."
            )
            .font(.footnote).foregroundStyle(.white.opacity(0.79))
            DisclosureGroup("How time is estimated") {
                Text(
                    "Off Pillow pairs an open with the next matching close. Switching apps, missed triggers and delays affect estimates. A new open replaces an unfinished session. Redirects and gaps over four hours are excluded. Time is split at midnight. The average uses complete sessions ending in this period. Apple Screen Time data is never read."
                )
                .font(.footnote).padding(.top, 7)
            }.font(.subheadline.weight(.semibold))
            if snapshot?.month.earliest != nil || failed {
                Button("Delete app activity", role: .destructive) { deleting = true }.buttonStyle(.glass)
            }
        }.padding(19).panel(26)
    }
}
// Keep gesture updates local to the small chart. Dragging over the bars
// should never make SwiftUI re-pair a month of timestamps on each frame.
private struct HourChart: View {
    let report: AppReport
    @State private var selectedHour: Int?
    var body: some View {
        let peak = max(1, report.hours.max() ?? 1)
        let active = selectedHour ?? report.busiest.first
        return VStack(alignment: .leading, spacing: 12) {
            Text("Opens by hour").font(.headline)
            if let hour = active {
                HStack(alignment: .firstTextBaseline) {
                    Text((hour * 60).asClock).font(.numeral(24))
                    Text("· \(report.hours[hour]) \(report.hours[hour] == 1 ? "open" : "opens")").font(.subheadline)
                    Spacer()
                    if report.busiest.contains(hour) {
                        Text("Peak hour").font(.caption.bold()).foregroundStyle(Color.apricot)
                    }
                }
            } else {
                Text("No opens in this period.").font(.subheadline)
            }
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<24, id: \.self) { hour in
                        let selected = active == hour
                        Capsule().fill(
                            report.hours[hour] == 0
                                ? Color.white.opacity(0.19) : selected ? Color.apricot : Color.mist.opacity(0.8)
                        )
                        .frame(height: max(3, geo.size.height * CGFloat(report.hours[hour]) / CGFloat(peak)))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }.contentShape(Rectangle()).gesture(
                    DragGesture(minimumDistance: 0).onChanged { value in
                        selectedHour = min(23, max(0, Int(24 * value.location.x / max(1, geo.size.width))))
                    })
            }.frame(height: 78)
                .accessibilityElement().accessibilityLabel("Opens by hour")
                .accessibilityValue(active.map { "\(($0 * 60).asClock), \(report.hours[$0])" } ?? "No opens")
                .accessibilityAdjustableAction { direction in
                    selectedHour = min(23, max(0, (active ?? 0) + (direction == .increment ? 1 : -1)))
                }
            HStack(spacing: 0) {
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    Text((hour * 60).asClock).font(.caption2).foregroundStyle(.white.opacity(0.79)).lineLimit(1)
                        .minimumScaleFactor(0.68).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.padding(19).panel(26)
    }

}

private struct SessionList: View {
    let report: AppReport
    @State private var choice: TrackedApp?
    private var shown: [AppReport.Entry] { report.entries.filter { choice == nil || $0.event.app == choice } }
    var body: some View {
        let records = shown
        let durations = records.compactMap(\.duration)
        let average = durations.isEmpty ? nil : Int((durations.reduce(0, +) / Double(durations.count)).rounded())
        List {
            Section {
                Picker("App", selection: $choice) {
                    Text("All").tag(TrackedApp?.none)
                    ForEach(TrackedApp.allCases) { app in Text(app.name).tag(Optional(app)) }
                }.pickerStyle(.menu)
                LabeledContent("Average session", value: averageLength(average))
                LabeledContent("Matched closes", value: durations.count.formatted())
            } footer: {
                Text(
                    "Timestamps come from Shortcuts. Attempts and unmatched opens add no time. A session that started before this range contributes only the time inside it."
                )
            }
            Section(report.days == 1 ? "Today" : "Last \(report.days) days") {
                if records.isEmpty { Text("No recorded opens.").foregroundStyle(.secondary) }
                ForEach(records) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(item.event.app.name).font(.headline).foregroundStyle(item.event.app.swatch)
                            Spacer()
                            Text(outcome(item)).font(.subheadline.weight(.medium)).monospacedDigit()
                        }
                        Text(stamp(item)).font(.footnote).foregroundStyle(.secondary)
                    }.padding(.vertical, 4).accessibilityElement(children: .combine)
                }
            }
        }.navigationTitle("Recorded opens").navigationBarTitleDisplayMode(.inline)
    }
    private func outcome(_ item: AppReport.Entry) -> String {
        if item.event.kind == .redirected { return "Redirect requested" }
        if item.tooLong { return "Gap over 4h" }
        guard let duration = item.counted else { return "Unmatched" }
        return elapsed(Int(duration.rounded())) + " est."
    }
    private func stamp(_ item: AppReport.Entry) -> String {
        let start = item.event.time
        let prefix = "\(start.monthAndDay) · \(start.formatted(date:.omitted,time:.standard))"
        guard let end = item.end else { return prefix }
        let day = Calendar.current.isDate(start, inSameDayAs: end) ? "" : "\(end.monthAndDay) · "
        return prefix + " – " + day + end.formatted(date: .omitted, time: .standard)
    }
}
#endif
