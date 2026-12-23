import SwiftUI

struct Today: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("nickname") private var nickname = ""
    @ScaledMetric(relativeTo: .largeTitle) private var size = 43.0
    let light: Light

    private var timeOfDay: String {
        switch Calendar.current.component(.hour, from: store.now) {
        case 5...11: "Good morning"
        case 12...16: "Good afternoon"
        case 17...21: "Good evening"
        default: "Good night"
        }
    }
    private var greeting: String {
        if let h = store.wakeHabit, h.active, h.id == store.focus?.id, h.open(store.now), !h.done(store.now),
            store.now.timeIntervalSince(h.start(store.now)) < 7200
        {
            if store.morning?.method != .direct && !store.needsFirstStop(h, at: store.now) { return "You’re up" }
            return "Time to get up"
        }
        return timeOfDay
    }
    private var summary: String {
        let left = store.due.count
        let today = store.journal.visits.filter { $0.day == LocalDay.key(store.now) && $0.completed != nil }.count
        if !store.list.contains(where: \.active) {
            return store.list.isEmpty ? "Start with a routine." : "Your routines are paused."
        }
        if left > 0 {
            return left == 1 ? "1 routine to go" : "\(left) routines to go"
        }
        if let future = store.upcoming.first { return "Next routine at \(future.next(store.now).timeOnly)" }
        if today > 0 { return "You’re all set for today." }
        return "Nothing due right now."
    }
    @AppStorage("wakeLayout") private var style = WakeLayout.lake.rawValue
    var body: some View {
        if store.showingWake, let pair = store.bathroomChecks {
            WakeSequence(journal: pair.journal, mirror: pair.mirror, layout: WakeLayout(rawValue: style) ?? .lake)
        } else {
            regular.padding(.bottom, 12)
        }
    }
    private var regular: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > 555 && proxy.size.height < 450
            let stack =
                wide
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 15))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            ScrollView(showsIndicators: false) {
                stack {
                    header.frame(maxWidth: wide ? proxy.size.width * 0.38 : .infinity)
                    if !wide {
                        Color.clear.frame(minHeight: typeSize.isAccessibilitySize ? 18 : 75, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture { store.sheet = .sky }
                            .accessibilityElement().accessibilityLabel("Preview daylight, \(light.name)")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { store.sheet = .sky }
                    }
                    VStack(spacing: 0) {
                        if let h = store.focus {
                            if store.list.count > 1 { routineSwitcher(h).padding(.bottom, 10) }
                            Group {
                                if let p = store.plan(for: h), store.needsFirstStop(h, at: store.now) {
                                    StopCard(habit: h, plan: p)
                                } else {
                                    FocusPanel(h: h)
                                }
                            }
                            .id(h.id).transition(.opacity.combined(with: .move(edge: .bottom)))
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 30).onEnded { drag in
                                    guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5
                                    else { return }
                                    cycle(h, step: drag.translation.width < 0 ? 1 : -1)
                                })
                        } else {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("What would you like to do each day?").font(.heading(28))
                                PrimaryButton(label: "Create a routine", icon: "plus") {
                                    store.sheet = .edit(Habit())
                                }
                            }.padding(18).panel(32)
                        }
                    }.frame(maxWidth: .infinity)
                }.frame(minHeight: max(0, proxy.size.height), alignment: wide ? .center : .top)
                    .padding(.horizontal, 16)
            }.scrollBounceBehavior(.basedOnSize).pausesArtworkWhileScrolling()
        }
    }
    private var header: some View {
        let streak = store.journal.report(now: store.now).streak.current
        let date = store.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Button {
                    store.showDay(store.now)
                } label: {
                    HStack(spacing: 5) {
                        ViewThatFits(in: .horizontal) {
                            Text(date).fixedSize()
                            Text(store.now.monthAndDay)
                        }.font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.73)
                        Image(systemName: "chevron.down").font(.caption2.bold()).opacity(0.8)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(date)
                Spacer(minLength: 0)
                PillowGlassGroup {
                    HStack(spacing: 9) {
                        if store.bathroomFlow {
                            Button { store.sheet = .recap } label: {
                                Image(systemName: "photo.stack").circleButton()
                            }.buttonStyle(.plain).accessibilityLabel("Mirror recap")
                        } else { Button {
                            store.filterID = nil
                            store.tab = .stats
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill").foregroundStyle(Color.apricot)
                                Text("\(streak)").font(.system(.body, design: .rounded, weight: .bold))
                            }.padding(.horizontal, 13).frame(height: 44).controlGlass()
                        }.buttonStyle(.plain).accessibilityLabel("Current streak, \(streak) days") }
                        AddRoutineButton()
                        Button {
                            store.sheet = .settings
                        } label: {
                            Image(systemName: "gearshape.fill").font(.system(size: 18)).circleButton()
                        }.buttonStyle(.plain).accessibilityLabel("Settings")
                    }
                }
            }.padding(.bottom, typeSize.isAccessibilitySize ? 5 : 13)
            Text(name.isEmpty ? greeting : "\(greeting), \(name)")
                .font(.heading(min(size, 64))).tracking(-1.65).lineLimit(name.isEmpty ? 1 : 2)
                .minimumScaleFactor(0.68).fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
            if let h = store.wakeHabit, h.active, h.id == store.focus?.id || store.bathroomFlow {
                WakeLink(h: h).padding(.top, 11)
            } else {
                Button {
                    store.tab = .plan
                } label: {
                    HStack(spacing: 6) {
                        if store.due.isEmpty && !store.list.isEmpty && store.upcoming.isEmpty
                            && store.list.contains(where: { $0.done(store.now) })
                        {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mist)
                        }
                        Text(summary).font(.body.weight(.medium)).lineLimit(2)
                        if !store.due.isEmpty { Image(systemName: "chevron.right").font(.caption2.bold()) }
                    }.foregroundStyle(.white.opacity(0.93)).shadow(color: .black.opacity(0.22), radius: 6, y: 2)
                        .padding(.top, 5).padding(.bottom, 10).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(.leading, 7).padding(.trailing, 4).padding(.top, 6)
    }
    func cycle(_ h: Habit, step: Int) {
        let list = store.sorted
        guard list.count > 1, let i = list.firstIndex(where: { $0.id == h.id }) else { return }
        withAnimation(reduce ? nil : .smooth(duration: 0.27)) {
            store.selected = list[(i + step + list.count) % list.count].id
        }
    }
    func routineSwitcher(_ h: Habit) -> some View {
        HStack(spacing: 10) {
            Button {
                cycle(h, step: -1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous routine")
            Menu {
                ForEach(store.sorted) { item in
                    Button {
                        store.selected = item.id
                    } label: {
                        Label(item.title, systemImage: item.id == h.id ? "checkmark" : item.symbol)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    if store.sorted.count <= 8 {
                        ForEach(store.sorted) { item in
                            Capsule().fill(.white.opacity(item.id == h.id ? 1 : 0.42))
                                .frame(width: item.id == h.id ? 17 : 6, height: 6)
                        }
                    } else {
                        Text("\((store.sorted.firstIndex(of:h) ?? 0)+1) of \(store.list.count)").font(
                            .footnote.bold())
                    }
                }.frame(minHeight: 44)
            }.accessibilityLabel("Choose routine")
            Button {
                cycle(h, step: 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next routine")
        }.font(.subheadline.weight(.bold)).buttonStyle(.plain)
            .glassEffect(.regular.tint(.black.opacity(0.1))).frame(maxWidth: .infinity)
    }
}

struct FocusPanel: View {
    @AppStorage(MirrorChoice.key) private var photoChoice = ""
    @Environment(BrushStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    let h: Habit
    private var now: Date { store.now }
    private var completed: Bool { h.active && h.done(now) }
    private var due: Bool { h.open(now) && !completed }
    private var subtitle: String {
        if !h.active { return "Paused" }
        if completed, let finish = h.completed {
            if !Calendar.current.isDate(finish, inSameDayAs: now) { return "Yesterday at \(finish.timeOnly)" }
            return "Completed at \(finish.timeOnly)"
        }
        if !due { return "\(h.dayLabel) · \(h.proof.rawValue)" }
        if h.isBathroomMirror { return "\(h.dayLabel) at \(h.minutes.asClock)" }
        if !Calendar.current.isDate(h.start(now), inSameDayAs: now) {
            return "Due since yesterday at \(h.minutes.asClock)"
        }
        if typeSize.isAccessibilitySize && h.days.count == 7 { return "Daily at \(h.minutes.asClock)" }
        return "\(h.dayLabel) at \(h.minutes.asClock)"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 13) {
                if !typeSize.isAccessibilitySize { HabitGlyph(symbol: h.symbol, tint: h.color, size: 52) }
                Button {
                    store.sheet = .edit(h)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(h.title).font(.system(.title2, design: .default, weight: .semibold)).tracking(-0.55)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 3).minimumScaleFactor(0.8)
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 4) {
                            if completed { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mist) }
                            Text(subtitle).lineLimit(2).multilineTextAlignment(.leading)
                        }.font(.subheadline).foregroundStyle(.white.opacity(0.8)).fixedSize(
                            horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Edit \(h.title)")
                Menu {
                    Button("Edit routine", systemImage: "pencil") { store.sheet = .edit(h) }
                    Button("View stats", systemImage: "chart.bar.fill") {
                        store.filterID = h.id
                        store.tab = .stats
                    }
                    if let visit = store.visit(for: h), completed {
                        Button(visit.note == nil ? "Add a note" : "Edit note", systemImage: "note.text") {
                            store.sheet = .note(visit)
                        }
                    }
                    if h.remaining(now) != nil {
                        Button("Reset timer", systemImage: "arrow.counterclockwise") {
                            store.controlTimer(h, reset: true)
                        }
                    }
                    if completed {
                        Button("Undo check-in", systemImage: "arrow.uturn.backward", role: .destructive) {
                            store.confirmUndo = h
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.body.bold()).frame(width: 44, height: 44)
                        .background(.white.opacity(0.11), in: Circle())
                }.accessibilityLabel("Routine options")
            }
            if due {
                if let p = store.plan(for: h), p.method != .direct, let arrived = store.arrival,
                    arrived.applies(to: p, habit: h, at: now)
                {
                    Label(
                        "\(arrived.travel ? "Travel walk" : p.method.label) complete · \(arrived.time.timeOnly)",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.mist)
                }
                actionArea
            } else if completed {
                success
            } else {
                Divider()
                if h.isWakeCheck && h.active && h.block && Routine.required(in: store.list, at: now) == nil {
                    Label("Instagram and TikTok available", systemImage: "lock.open.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.mist)
                }
                Label(
                    h.active
                        ? "\(h.isWakeCheck ? "Checks start " : "")\(h.next(now).relativeDay(now)) at \(h.next(now).timeOnly)"
                        : "Resume to start checking in again.",
                    systemImage: h.active ? "clock" : "pause.fill"
                ).font(.subheadline)
                PrimaryButton(
                    label: h.active ? "Edit schedule" : "Resume routine", icon: h.active ? "calendar" : "play.fill"
                ) {
                    if h.active { store.sheet = .edit(h) } else { store.toggleActive(h) }
                }
            }
        }.padding(18).panel(33, shade: 0.17)
            .animation(reduce ? nil : .snappy(duration: 0.32), value: completed)
    }

    @ViewBuilder private var actionArea: some View {
        if let goal = h.goal(now) {
            Label("Goal by \(goal.timeOnly)", systemImage: "flag.fill").font(.subheadline.weight(.medium))
                .foregroundStyle(now <= goal ? Color.mist : Color.apricot)
        }
        if h.proof == .whoop {
            Text("Save your entry for \(h.journalLabel(now)) in WHOOP. Open the Journal calendar and check for a green dot under that day.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.87)).fixedSize(horizontal: false, vertical: true)
            Label("Use your Action Button in WHOOP or paste a screenshot here.", systemImage: "iphone.gen3")
                .font(.footnote).foregroundStyle(.white.opacity(0.8))
        } else if h.proof == .photo {
            Text(h.photoInstructions).font(.subheadline).foregroundStyle(.white.opacity(0.87)).fixedSize(
                horizontal: false, vertical: true
            )
            .padding(.horizontal, 3)
            if h.isBathroomMirror {
                if store.mirrorPulsing {
                    Label("Vibrating until your mirror photo passes", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Color.mist)
                }
                Label(photoChoice == "keep" ? "Kept only in your private recap." : "Discarded after verification.", systemImage: "lock.fill")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 3)
            }
        } else if h.proof == .timer {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if let left = h.remaining(store.clock) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(left == 0 ? "Time’s up" : h.pausedAt == nil ? "Time left" : "Paused")
                            Spacer()
                            Text(Int(ceil(left)).countdown).monospacedDigit().bold()
                        }
                        ProgressView(value: max(0, min(1, 1 - left / Double(max(1, h.duration))))).tint(
                            .accent(h.color))
                    }.font(.subheadline)
                } else {
                    Text("Check in when the timer ends.").font(.subheadline).foregroundStyle(.white.opacity(0.86))
                }
            }
        }
        if h.hasGuide {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    guideButton
                    mainAction.frame(minWidth: 175)
                }
                VStack(spacing: 10) {
                    guideButton
                    mainAction
                }
            }
        } else if h.proof == .timer {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                PrimaryButton(label: store.action(h), icon: h.remaining(store.clock) == 0 ? "checkmark" : "timer") {
                    store.perform(h)
                }
            }
        } else {
            mainAction
        }
    }
    private var guideButton: some View {
        Button {
            store.startTimer(h)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: h.pausedAt != nil ? "pause.fill" : "timer")
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    if let time = h.remaining(store.clock) {
                        Text(time <= 0 ? "Done" : Int(ceil(time)).countdown).monospacedDigit()
                    } else {
                        Text(h.duration.durationText)
                    }
                }
            }.fixedSize().font(.headline).frame(minHeight: 55).padding(.horizontal, 17)
                .background(.white.opacity(0.12), in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityLabel(
            "\(h.symbol == "mouth.fill" ? "Brushing guide" : "Timer"), \(h.duration.durationText)")
    }
    private var mainAction: some View {
        PrimaryButton(
            label: store.action(h), icon: h.proof == .timer ? "play.fill" : h.proof.symbol,
            busy: store.checking
        ) { store.perform(h) }
    }
    private var success: some View {
        VStack(spacing: 13) {
            Divider()
            if let visit = store.visit(for: h), let trace = visit.morning, (store.plan(for: h)?.followUp ?? 0) > 0 {
                FollowUpPrompt(visit: visit, trace: trace)
            }
            WeekRibbon(h: h)
            if let next = store.due.first {
                HStack(spacing: 10) {
                    PrimaryButton(label: "Next · \(next.title)", icon: "arrow.right") { store.show(next) }
                    if let visit = store.visit(for: h) {
                        Button {
                            store.sheet = .note(visit)
                        } label: {
                            Image(systemName: "square.and.pencil").frame(width: 52, height: 52)
                                .background(.white.opacity(0.12), in: Circle())
                        }.buttonStyle(.plain).accessibilityLabel(visit.note == nil ? "Add note" : "Edit note")
                    }
                }
            } else {
                HStack {
                    Label(
                        "\(h.next(now).relativeDay(now)) at \(h.next(now).timeOnly)", systemImage: "arrow.clockwise"
                    )
                    .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    if let visit = store.visit(for: h) {
                        Button {
                            store.sheet = .note(visit)
                        } label: {
                            Label(visit.note == nil ? "Add note" : "Edit note", systemImage: "square.and.pencil")
                                .font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 39)
                                .background(.white.opacity(0.12), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct WeekRibbon: View {
    @Environment(BrushStore.self) private var store
    let h: Habit
    var body: some View {
        let rows = store.journal.report(now: store.now, days: 7, habitID: h.id).grouped
        HStack(spacing: 0) {
            ForEach(-6...0, id: \.self) { offset in
                let date = store.now.addingDays(offset)
                let visits = rows[LocalDay.key(date)] ?? []
                Button {
                    store.showDay(date, for: h.id)
                } label: {
                    VStack(spacing: 7) {
                        Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption.weight(.semibold))
                            .opacity(offset == 0 ? 1 : 0.64)
                        DayMark(
                            visits: visits, now: store.now, highlight: offset == 0,
                            label: date.formatted(.dateTime.day()), check: true)
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel("\(date.monthAndDay), \(visits.statusText(at:store.now))")
            }
        }
    }
}
