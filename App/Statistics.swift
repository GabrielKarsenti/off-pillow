import SwiftUI
import UniformTypeIdentifiers

extension Report {
    var percent: String {
        guard let rate else { return "—" }
        return rate.formatted(.percent.precision(.fractionLength(0)))
    }
}

extension Report.Bin {
    var range: String { id == lastDay ? start.monthAndDay : "\(start.monthAndDay) – \(end.monthAndDay)" }
}

private enum ChartMetric: String, CaseIterable {
    case completion = "Completion"
    case delay = "Check-in delay"
    case timer = "Timer use"
    #if !SCREEN_TIME
    case redirects = "App redirects"
    #endif

    var icon: String {
        switch self {
        case .completion: "checkmark.circle"
        case .delay: "clock"
        case .timer: "timer"
        #if !SCREEN_TIME
        case .redirects: "arrow.triangle.branch"
        #endif
        }
    }
    var color: Color {
        switch self {
        case .completion: .mist
        case .delay: .apricot
        case .timer: .accent(3)
        #if !SCREEN_TIME
        case .redirects: .accent(2)
        #endif
        }
    }
    func height(_ r: Report) -> Int {
        switch self {
        case .completion: r.visits.count
        case .delay: r.typicalDelay.map { max(1, $0) } ?? 0
        case .timer: r.seconds
        #if !SCREEN_TIME
        case .redirects: r.returns
        #endif
        }
    }
    func value(_ r: Report) -> String {
        switch self {
        case .completion: return r.percent
        case .delay:
            guard let delay = r.typicalDelay else { return "—" }
            return delay == 0 ? "< 1 min" : (delay * 60).durationText
        case .timer: return r.seconds == 0 ? "0 min" : r.seconds.durationText
        #if !SCREEN_TIME
        case .redirects: return r.returns.formatted()
        #endif
        }
    }
    func detail(_ r: Report) -> String {
        switch self {
        case .completion: r.visits.statusText(at: r.now)
        case .delay: r.finished.isEmpty ? "No check-ins" : "\(value(r)) typical delay"
        case .timer: "\(value(r)) timed"
        #if !SCREEN_TIME
        case .redirects: "\(r.returns) \(r.returns == 1 ? "redirect" : "redirects")"
        #endif
        }
    }
    var explanation: String {
        switch self {
        case .completion: "Open routines don’t lower your rate."
        case .delay: "Median time between a scheduled start and a check-in."
        case .timer: "Full timers and guides followed by a check-in."
        #if !SCREEN_TIME
        case .redirects: "Times Shortcuts brought you back to Off Pillow. See App activity for named actions."
        #endif
        }
    }
}

struct Statistics: View {
    @AppStorage("statsChart") private var chartMode = ChartMetric.completion
    @Environment(BrushStore.self) private var store
    @AppStorage("reportDays") private var days = 7
    @State private var export = false
    @State private var exportFile: ReportFile?
    @State private var selected: Int?
    var body: some View {
        let all = store.journal.report(now: store.now, habitID: store.filterID)
        let report = store.journal.report(now: store.now, days: days == 0 ? nil : days, habitID: store.filterID)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Heading(title: "Stats")
                    HabitFilter().frame(maxWidth: 180, alignment: .trailing)
                    Button {
                        store.sheet = .explain
                    } label: {
                        Image(systemName: "info").font(.headline).circleButton()
                    }
                    .buttonStyle(.plain).accessibilityLabel("How stats work")
                }.padding(.horizontal, 5)
                #if !SCREEN_TIME
                Button {
                    store.sheet = .activity
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "chart.bar.xaxis").font(.title3).foregroundStyle(Color.mist)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("App activity").font(.headline)
                            Text("Instagram, TikTok & YouTube").font(.caption).foregroundStyle(.white.opacity(0.8))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }.padding(.horizontal, 17).padding(.vertical, 13).panel(23)
                }.buttonStyle(.plain).accessibilityIdentifier("stats.apps")
                #endif
                Picker("Date range", selection: $days) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("All").tag(0)
                }.pickerStyle(.segmented)
                if let error = store.historyError {
                    Label(error, systemImage: "exclamationmark.triangle").font(.footnote).padding(15).panel()
                }
                chart(report)
                if store.filterID == nil || store.filterID == store.wakeHabit?.id
                    || report.visits.contains(where: { $0.morning != nil })
                {
                    morningStats(report)
                }
                streaks(all)
                if report.finished.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("No check-ins in this range").font(.headline)
                        Text("Finish a routine to see when you usually check in and how long you spend on timers.")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.78))
                        Button("See routines") { store.tab = .plan }.buttonStyle(.glass).padding(.top, 4)
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
                }
                if !report.finished.isEmpty { rhythm(report) }
                if store.filterID == nil && store.titles.count > 1 { breakdown(report) }
                if report.visits.count > 1 { WeekdayChart(report: report) }
                if !report.finished.isEmpty { when(report) }
                if !report.visits.isEmpty {
                    Button {
                        exportFile = ReportFile(report)
                        export = true
                    } label: {
                        Label("Export these records", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(minHeight: 44)
                    }.buttonStyle(.glass).padding(.top, 4)
                    Text(
                        "CSV includes scheduled times, check-ins, first checks and follow-up answers. Notes, images and app activity stay private."
                    )
                    .font(.footnote).foregroundStyle(.white.opacity(0.67)).padding(.horizontal, 6)
                }
            }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 18)
        }.scrollIndicators(.hidden)
            .onChange(of: days) { selected = nil }
            .onChange(of: store.filterID) { selected = nil }
            .fileExporter(
                isPresented: $export, document: exportFile, contentType: .commaSeparatedText,
                defaultFilename: "Off-Pillow-\(LocalDay.key(store.now))"
            ) { result in
                if case .failure(let error) = result { store.message = error.localizedDescription }
            }
    }
    private func chart(_ report: Report) -> some View {
        let data = report.bins(days: days)
        let peak = max(data.map { chartMode.height($0.report) }.max() ?? 0, 1)
        let selectedBin = data.first { $0.id == selected }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Menu {
                        Picker("Chart metric", selection: $chartMode) {
                            ForEach(ChartMetric.allCases, id: \.self) { mode in
                                Label(mode.rawValue, systemImage: mode.icon).tag(mode)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(chartMode.rawValue)
                            Image(systemName: "chevron.down.circle.fill").symbolRenderingMode(.hierarchical)
                        }.font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1).minimumScaleFactor(0.8).frame(minHeight: 30).contentShape(Rectangle())
                    }.accessibilityIdentifier("chartMetric").accessibilityHint("Change the chart")
                    Text(chartMode.value(report)).font(
                        .numeral(chartMode == .delay || chartMode == .timer ? 35 : 48)
                    )
                    .tracking(-1.4).contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.55)
                }.frame(maxWidth: .infinity, alignment: .leading)
                chartKey(report).frame(maxWidth: 120)
            }.frame(minHeight: 86)
            HStack(spacing: 8) {
                ForEach(data) { bin in
                    column(bin, peak: peak)
                }
            }.padding(.top, 19).padding(.bottom, 14)
            Divider()
            if let bin = selectedBin {
                Button {
                    store.showDay(bin.start, for: store.filterID)
                } label: {
                    HStack {
                        Text(bin.range).font(.footnote.bold())
                        Spacer()
                        Text(chartMode.detail(bin.report)).font(.footnote).multilineTextAlignment(.trailing)
                        Image(systemName: "chevron.right").font(.caption2.bold())
                    }.frame(minHeight: 43).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("openChartDay")
            } else {
                Text(chartMode == .completion && report.rate != nil ? rangeSummary(report) : chartMode.explanation)
                    .font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.82)).padding(.top, 13)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.padding(19).panel(30, shade: 0.22)
            .onChange(of: chartMode) { selected = nil }
    }
    @ViewBuilder private func chartKey(_ report: Report) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch chartMode {
            case .completion:
                key(.mist, "Done", report.finished.count)
                key(.apricot, "Missed", report.missed)
                key(.white.opacity(0.5), "Open", report.pending)
            case .delay:
                key(chartMode.color, "Check-ins", report.finished.count)
            case .timer:
                key(chartMode.color, "Sessions", report.finished.filter { $0.seconds > 0 }.count)
            #if !SCREEN_TIME
            case .redirects:
                key(chartMode.color, "Days", report.daysWithReturns)
                key(
                    .white.opacity(0.5), "Today",
                    report.returnCounts.filter { $0.day == LocalDay.key(report.now) }.reduce(0) { $0 + $1.count })
            #endif
            }
        }
    }
    private func column(_ bin: Report.Bin, peak: Int) -> some View {
        let sub = bin.report
        let unit = 98.0 / Double(peak)
        let active = selected == bin.id
        return Button {
            selected = active ? nil : bin.id
        } label: {
            VStack(spacing: 9) {
                ZStack(alignment: .bottom) {
                    Capsule().fill(.white.opacity(active ? 0.21 : 0.075))
                    if chartMode == .completion {
                        VStack(spacing: 0) {
                            Rectangle().fill(.white.opacity(0.42)).frame(height: unit * Double(sub.pending))
                            Rectangle().fill(Color.apricot).frame(height: unit * Double(sub.missed))
                            Rectangle().fill(Color.mist).frame(height: unit * Double(sub.finished.count))
                        }.clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if chartMode.height(sub) > 0 {
                        let height = unit * Double(chartMode.height(sub))
                        RoundedRectangle(cornerRadius: 8)
                            .fill(
                                LinearGradient(
                                    colors: [chartMode.color, chartMode.color.opacity(0.64)], startPoint: .top,
                                    endPoint: .bottom)
                            )
                            .frame(height: max(3, height))
                    }
                }.frame(maxWidth: 22).frame(height: 98).clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay {
                        if active { RoundedRectangle(cornerRadius: 9).stroke(.white, lineWidth: 1.8) }
                    }
                Text(bin.label).font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(active ? 1 : 0.74)).minimumScaleFactor(0.65).lineLimit(1)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("\(bin.range), \(chartMode.detail(sub))")
            .accessibilityIdentifier("chartColumn.\(bin.id)")
            .accessibilityAddTraits(active ? .isSelected : [])
    }
    func rangeSummary(_ report: Report) -> String {
        guard let first = report.visits.first else { return "" }
        let since = days == 0 ? store.journal.since ?? first.start : store.now.addingDays(1 - days)
        if let tracking = store.journal.since, since < Calendar.current.startOfDay(for: tracking) {
            return "Tracking since \(tracking.monthAndDay). Earlier days are blank."
        }
        if days > 0, let since = store.journal.since,
            since < Calendar.current.startOfDay(for: store.now.addingDays(2 - 2 * days))
        {
            let end = Calendar.current.startOfDay(for: store.now.addingDays(1 - days)).addingTimeInterval(-1)
            let earlier = store.journal.report(now: end, days: days, habitID: store.filterID)
            let previous = Report(now: store.now, visits: earlier.visits)
            if let a = report.rate, let b = previous.rate {
                let diff = Int((100 * a).rounded()) - Int((100 * b).rounded())
                if diff == 0 { return "Same completion rate as the previous \(days) days." }
                return
                    "\(diff > 0 ? "Up" : "Down") \(abs(diff)) percentage \(abs(diff) == 1 ? "point" : "points") from the previous \(days) days."
            }
        }
        let done = report.finished.count
        let missed = report.missed
        return "\(done) completed, \(missed) missed. Open routines don’t count yet."
    }
    func key(_ color: Color, _ label: String, _ count: Int) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).foregroundStyle(.white.opacity(0.87))
            Spacer()
            Text("\(count)").fontWeight(.bold).monospacedDigit()
        }.font(.subheadline)
    }
    func morningStats(_ report: Report) -> some View {
        let stats = MorningSummary(visits: report.visits)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mornings", systemImage: "sunrise.fill").font(.headline)
                Spacer()
                Button("Wake plan") { store.showWakePlan() }.buttonStyle(.glass).font(.subheadline.weight(.medium))
            }
            if let minutes = stats.medianMinutes {
                let met = stats.withinGoal
                let count = stats.total
                Text(minutes == 0 ? "Under a minute" : "\(minutes) min to first check")
                    .font(.heading(27)).tracking(-0.7)
                Text(
                    "Median across \(count) finished \(count == 1 ? "morning" : "mornings"). \(stats.daysWithMovement) included a walk or scan."
                )
                .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                if stats.withGoal > 0, store.morning?.goal != nil {
                    ProgressView(value: Double(met), total: Double(stats.withGoal)).tint(Color.mist)
                    Text("\(met) of \(stats.withGoal) within the first-check goal").font(
                        .subheadline.weight(.semibold))
                }
                if stats.confirmedUp + stats.returned > 0 {
                    Divider()
                    HStack {
                        metric("Stayed up", String(stats.confirmedUp))
                        metric("Back to bed", String(stats.returned))
                    }
                    Text("Only mornings you answered are included.").font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Text(
                    "Finish a wake plan to see time to your first check. Older check-ins stay in your routine history."
                )
                .font(.subheadline).foregroundStyle(.white.opacity(0.83))
            }
        }.padding(19).panel(27)
    }
    func streaks(_ all: Report) -> some View {
        let streak = all.streak
        return VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("Streaks", systemImage: "flame.fill").font(.headline).foregroundStyle(Color.apricot)
                Spacer()
                Text("All time").font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.7))
            }
            HStack(spacing: 19) {
                metric("Current", plural(streak.current))
                Divider().frame(height: 46)
                metric("Best", plural(streak.best))
            }
        }.padding(19).panel(27, shade: 0.24)
    }
    func plural(_ n: Int) -> String { "\(n) \(n == 1 ? "day" : "days")" }
    func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.numeral(25)).tracking(-0.65).lineLimit(1).minimumScaleFactor(0.64)
            Text(label).font(.footnote).foregroundStyle(.white.opacity(0.76)).lineLimit(2)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    func rhythm(_ report: Report) -> some View {
        let delay = report.typicalDelay ?? 0
        return VStack(alignment: .leading, spacing: 17) {
            Text("Your timing").smallHeading()
            HStack(spacing: 19) {
                metric("Average check-in", report.averageClock?.asClock ?? "—")
                Divider().frame(height: 46)
                metric("Typical delay", delay == 0 ? "< 1 min" : (delay * 60).durationText)
            }
            Divider()
            HStack(spacing: 19) {
                metric("Time on timers", report.seconds == 0 ? "0 min" : report.seconds.durationText)
                Divider().frame(height: 46)
                #if !SCREEN_TIME
                metric("App redirects", String(report.returns))
                #else
                metric("Active days", String(Set(report.finished.map(\.day)).count))
                #endif
            }
            let goal = report.goalResults
            if goal.total > 0 {
                Divider()
                HStack {
                    Label("On time", systemImage: "flag.fill").font(.subheadline.weight(.semibold)).foregroundStyle(
                        Color.mist)
                    Spacer()
                    Text("\(goal.met) of \(goal.total) goals met").font(.subheadline)
                }
                ProgressView(value: Double(goal.met) / Double(goal.total)).tint(.mist)
            }
        }.padding(19).panel(27)
    }
    func breakdown(_ report: Report) -> some View {
        let records = Dictionary(grouping: report.visits, by: \.habitID)
        return VStack(alignment: .leading, spacing: 15) {
            Text("By routine").smallHeading()
            ForEach(store.titles) { h in
                if let rows = records[h.id] {
                    let group = Report(now: report.now, visits: rows)
                    Button {
                        store.filterID = h.id
                    } label: {
                        HStack(spacing: 12) {
                            HabitGlyph(symbol: h.symbol, tint: rows.last?.color ?? 0, size: 39)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(h.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Spacer()
                                    Text(group.percent).font(.subheadline.bold())
                                }
                                ProgressView(value: group.rate ?? 0).tint(.accent(rows.last?.color ?? 0))
                            }
                            Image(systemName: "chevron.right").font(.caption2.bold()).opacity(0.7)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.padding(19).panel(27)
    }
    func when(_ report: Report) -> some View {
        let records = Dictionary(grouping: report.finished, by: { PartOfDay.part($0.clock ?? 0) })
        return VStack(alignment: .leading, spacing: 16) {
            Text("When you check in").smallHeading()
            ForEach(PartOfDay.allCases, id: \.self) { part in
                let count = records[part]?.count ?? 0
                HStack(spacing: 10) {
                    Image(systemName: part.icon).font(.footnote).foregroundStyle(Color.apricot).frame(width: 19)
                    Text(part.title).font(.subheadline).frame(width: 80, alignment: .leading)
                    ProgressView(value: Double(count) / Double(max(1, report.finished.count))).tint(.mist)
                    Text("\(count)").font(.subheadline.monospacedDigit()).frame(minWidth: 23, alignment: .trailing)
                }
            }
        }.padding(19).panel(27)
    }

}

struct ReportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    // Snapshot the range on tap. Format dates and encode rows only when the
    // system actually writes the file, never while swiping between tabs.
    private let contents: @Sendable () -> Data
    init(_ report: Report) { contents = { Data(report.csv.utf8) } }
    init(configuration: ReadConfiguration) throws {
        let bytes = configuration.file.regularFileContents ?? Data()
        contents = { bytes }
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents())
    }
}

struct StatsGuide: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Completion") {
                    Text(
                        "Finished routines count immediately. Wake checks close at midnight. Other routines close at their next daily reset. Paused and unscheduled days are left out."
                    )
                    Text(
                        "Tap the chart title to switch measures. Tap a bar for dates and totals. Longer ranges group days together. The detail below a bar opens History on its first day."
                    )
                }
                Section("Mornings") {
                    Text(
                        "The first check is when you finished your walk or scan. With Task only it is your task finish. The median uses completed mornings and measures from the scheduled start. These are recorded actions, not sleep measurements."
                    )
                    Text(
                        "The first-check goal can differ from a routine’s finish goal. Still up? counts only your answers. No answer means unknown."
                    )
                }
                Section("Streaks") {
                    Text(
                        "Finish every scheduled routine in a day to extend your streak. Days off don’t break it. Choose one routine to see its own streak."
                    )
                }
                Section("Timing") {
                    Text(
                        "Each check belongs to the day its routine started. The average uses local clock time. Typical delay is the median time from the scheduled start to the check-in."
                    )
                    Text("Timer time counts finished timers and full guides followed by a successful photo.")
                    Text(
                        "Set Finish within on a routine to track a time goal. Completed and missed routines with a goal count in this measure. Finishing later still adds a check-in and counts toward streaks."
                    )
                }
                #if !SCREEN_TIME
                Section("App redirects") {
                    Text(
                        "Returns count times Shortcuts actually brought you back to a required check, dated when you returned. App activity separately counts attempts from named actions, including ones where a redirect failed. The original shared action supplies no app name."
                    )
                }
                #endif
                Section("History") {
                    Text(
                        "Off Pillow keeps its history on this iPhone. If you upgraded, only the most recent check-in for each routine was available to bring over."
                    )
                }
            }.navigationTitle("How stats work").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct WeekdayChart: View {
    let report: Report
    @State private var chosen: Int?
    private let week = [2, 3, 4, 5, 6, 7, 1]
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Completion by weekday").smallHeading()
            HStack(spacing: 3) {
                ForEach(week, id: \.self) { day in
                    let sample = report.weekday(day)
                    let selected = chosen == day
                    let label = Calendar.current.shortStandaloneWeekdaySymbols[day - 1]
                    Button {
                        chosen = chosen == day ? nil : day
                    } label: {
                        VStack(spacing: 7) {
                            ZStack {
                                Circle().strokeBorder(.white.opacity(0.13), lineWidth: 4)
                                if let rate = sample.rate {
                                    Circle().inset(by: 2).trim(from: 0, to: rate)
                                        .stroke(Color.mist, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                    Text("\(sample.finished.count)").font(
                                        .system(size: 12, weight: .semibold, design: .rounded))
                                } else {
                                    Text("–").opacity(0.5)
                                }
                            }.aspectRatio(1, contentMode: .fit).frame(maxWidth: 38)
                            Text(label).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(selected ? Color.mist : Color.white.opacity(0.76))
                        }.frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(.white.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 15))
                    }.buttonStyle(.plain).accessibilityLabel(
                        "\(label), \(sample.finished.count) done, \(sample.missed) missed"
                    )
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if let chosen {
                let sample = report.weekday(chosen)
                let label = Calendar.current.weekdaySymbols[chosen - 1]
                Text("\(label) · \(sample.finished.count) done, \(sample.missed) missed")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8))
            } else {
                Text("Each ring shows the rate. Tap a day for its counts.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.76))
            }
        }.padding(19).panel(27)
    }
}
