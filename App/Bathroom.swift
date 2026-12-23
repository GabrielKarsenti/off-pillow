import SwiftUI

enum WakeLayout: Int, CaseIterable {
    case dial = 1, paper, lake, pace, mirror
    var name: String {
        switch self {
        case .dial: "Dial"
        case .paper: "Daybook"
        case .lake: "First light"
        case .pace: "Pace"
        case .mirror: "Looking glass"
        }
    }
    var light: Bool { self == .paper || self == .mirror }
    var ink: Color {
        switch self {
        case .paper: Color(rgb: 0x201D19)
        case .mirror: Color(rgb: 0x0B342D)
        default: .white
        }
    }
    var accent: Color {
        switch self {
        case .dial: Color(rgb: 0xFF9F32)
        case .paper: Color(rgb: 0x264BD9)
        case .lake: .white
        case .pace: Color(rgb: 0xC6FF43)
        case .mirror: ink
        }
    }
}

struct Bathroom: View {
    let light: Light
    let moving: Bool
    let layout: WakeLayout
    var body: some View {
        switch layout {
        case .lake:
            Lake(light: light, moving: moving)
                .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0),
                    .init(color: .black.opacity(0.52), location: 0.36),
                    .init(color: .black.opacity(0.02), location: 0.46),
                    .init(color: .black.opacity(0.64), location: 0.73),
                    .init(color: .black.opacity(0.78), location: 1)], startPoint: .top, endPoint: .bottom))
        case .dial: Color(rgb: 0x101011)
        case .paper: Color(rgb: 0xFAF8F1)
        case .pace: Color.black
        case .mirror:
            ZStack {
                Color(rgb: 0xE1E8DF)
                Canvas { context, size in
                    let w = size.width
                    for i in 0...5 {
                        var path = Path()
                        path.move(to: CGPoint(x: -40, y: size.height * 0.24 + CGFloat(i) * 133))
                        path.addLine(to: CGPoint(x: w + 40, y: CGFloat(i) * 133 - 40))
                        context.stroke(path, with: .color(.white.opacity(0.76)), lineWidth: 78)
                    }
                }.blur(radius: 22)
            }.accessibilityHidden(true)
        }
    }
}

private struct Graduations: View {
    var fraction: CGFloat
    var color: Color
    var round: Bool
    var body: some View {
        Canvas { context, size in
            let count = round ? 120 : 54
            let r = size.width * 0.49
            for index in 0..<count {
                let t = CGFloat(index) / CGFloat(count)
                let shade = t < fraction ? color : Color.white.opacity(0.21)
                if round {
                    let theta = 2 * CGFloat.pi * t
                    let major = index.isMultiple(of: 5)
                    func point(_ radius: CGFloat) -> CGPoint {
                        .init(x: size.width / 2 + sin(theta) * radius,
                              y: size.height / 2 - cos(theta) * radius)
                    }
                    var p = Path()
                    p.move(to: point(r))
                    p.addLine(to: point(r - (major ? 20 : 10)))
                    context.stroke(p, with: .color(shade), lineWidth: major ? 2.9 : 1.45)
                } else {
                    let step = size.width / CGFloat(count)
                    let bar = CGRect(x: step * CGFloat(index), y: 0, width: step * 0.62, height: size.height)
                    context.fill(Path(bar), with: .color(shade))
                }
            }
        }.accessibilityHidden(true)
    }
}

struct WakeSequence: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage(MirrorChoice.key) private var choice = ""
    @State private var showHow = false
    let journal: Habit
    let mirror: Habit
    let layout: WakeLayout
    private var now: Date { store.now }
    private var phase: WakeUsage.Status? { store.allowance }
    private var task: Habit? { WakeUsage.next(store.list, at: now) }
    private var first: Bool { task?.proof == .whoop }
    private var upcoming: Bool { !journal.open(now) || !mirror.open(now) }
    private var next: String { first ? "WHOOP Journal" : "Mirror photo" }
    private var fraction: CGFloat {
        guard let phase else { return 0 }
        return phase.remaining / phase.stage.limit
    }
    private var step: String { first ? "Step 1 of 2" : "Step 2 of 2" }
    private var after: String {
        if first && !mirror.done(now) { return "Then 2 more minutes before your mirror photo." }
        return "Finish to use both apps freely until tomorrow."
    }
    private var accent: Color { layout.accent }
    private var caption: String { phase?.exhausted == true ? "Check required" : "Estimated time left" }

    private var tools: some View {
        HStack(spacing: 2) {
            Button { store.showWakePlan() } label: {
                Label(mirror.start(now).timeOnly, systemImage: "alarm")
                    .font(.body.weight(.medium)).frame(minHeight: 44)
            }.accessibilityLabel("Wake plan at \(mirror.start(now).timeOnly)").accessibilityIdentifier("wake.plan")
            Spacer()
            if journal.done(now) || mirror.done(now) {
                Menu {
                    ForEach([journal, mirror].filter { $0.done(now) }) { completed in
                        Section(completed.title) {
                            if let visit = store.visit(for: completed) {
                                Button("Edit note", systemImage: "square.and.pencil") { store.sheet = .note(visit) }
                            }
                            Button("Undo check-in", systemImage: "arrow.uturn.backward", role: .destructive) {
                                store.confirmUndo = completed
                            }
                        }
                    }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .accessibilityLabel("Completed checks")
            }
            Button { store.sheet = .recap } label: { Image(systemName: "photo.stack").frame(width: 44, height: 44) }
                .accessibilityLabel("Mirror recap")
            Button { store.sheet = .settings } label: { Image(systemName: "gearshape").frame(width: 44, height: 44) }
                .accessibilityLabel("Settings")
        }.font(.title3).buttonStyle(.plain)
    }
    private func time(_ points: CGFloat, _ weight: Font.Weight, _ design: Font.Design = .default) -> some View {
        Text(phase?.label ?? "0:00").font(.system(size: points, weight: weight, design: design))
            .monospacedDigit().tracking(-points * 0.05).lineLimit(1).minimumScaleFactor(0.48)
            .contentTransition(.numericText(countsDown: true))
            .accessibilityLabel("\((phase?.seconds ?? 0) / 60) minutes, \((phase?.seconds ?? 0) % 60) seconds")
            .accessibilityIdentifier("wake.balance")
    }
    private var info: some View {
        Button { showHow = true } label: {
            HStack(spacing: 6) {
                Text(caption)
                Image(systemName: "info.circle").accessibilityHidden(true)
            }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
        }.buttonStyle(.plain).accessibilityHint("How shared time works")
    }
    private var apps: some View {
        Text("Instagram + TikTok").font(.body.weight(.medium))
    }
    private var edit: some View {
        Button { store.sheet = .edit(task ?? mirror) } label: {
            Image(systemName: "pencil").font(.body).frame(width: 44, height: 44)
        }.buttonStyle(.plain).accessibilityLabel("Edit \((task ?? mirror).title)")
    }
    private var action: some View {
        Button {
            if upcoming { store.showWakePlan() }
            else if let task { store.perform(task) }
            else { store.showDay(now) }
        } label: {
            HStack {
                Text(upcoming ? "Edit schedule" : task.map { store.action($0) } ?? "View today’s history")
                    .font(.headline)
                if layout == .pace || layout == .paper { Spacer(minLength: 6); Image(systemName: "arrow.right") }
            }.padding(.horizontal, 21).padding(.vertical, 14).frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(layout.light ? .white : .black)
                .background(accent, in: RoundedRectangle(cornerRadius: layout == .pace ? 9 : layout == .paper ? 14 : 32))
        }.buttonStyle(.plain)
    }
    @ViewBuilder private var proofNote: some View {
        if task?.isBathroomMirror == true {
            Text("Include your phone, reflection and a sink or shower.").font(.subheadline)
            Label(choice == "keep" ? "Private recap is on" : "Discarded after verification", systemImage: "lock")
                .font(.footnote)
        }
        if store.mirrorPulsing {
            Label("Vibrating until the photo passes", systemImage: "iphone.radiowaves.left.and.right")
                .font(.footnote)
        }
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    tools
                    if task == nil {
                        Spacer(minLength: 40)
                        Image(systemName: upcoming ? "moon" : "checkmark").font(.system(size: 54, weight: .light)).foregroundStyle(accent)
                        Text(upcoming ? "Rest easy" : "Morning complete").font(.largeTitle.bold()).padding(.vertical, 14)
                        Text("Instagram and TikTok available").font(.body)
                        Text("Next wake at \(mirror.next(now).timeOnly)").font(.body)
                        Spacer(minLength: 48)
                    } else {
                        switch layout {
                        case .dial: dial
                        case .paper: daybook
                        case .lake: sunrise
                        case .pace: pace
                        case .mirror: lookingGlass
                        }
                        VStack(spacing: 7) { proofNote }.padding(.bottom, 12)
                    }
                    action
                }
                .multilineTextAlignment(.center)
                .frame(minHeight: max(0, geo.size.height - 25))
                .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 21)
            }.scrollBounceBehavior(.basedOnSize).foregroundStyle(layout.ink)
                .background {
                    if layout == .lake && (task == nil || size.isAccessibilitySize) {
                        Color.black.opacity(0.36).ignoresSafeArea()
                    }
                }
        }
        .sheet(isPresented: $showHow) {
            NavigationStack {
                List {
                    Section("Two shared allowances") {
                        Text("First open after wake starts five minutes across Instagram and TikTok. Switch as often as you like. Verify WHOOP for two more minutes, then take your mirror photo. You can finish early.")
                        Text("Your phone estimates this from Shortcuts open and close events. A missing close can count time away. An app already in front can stay open past zero. The next open or switch checks again.")
                    }
                    Section("Shortcuts") {
                        Text("Use Check Off Pillow when either app opens and Pause Off Pillow Time when either closes. Choose Run Immediately for both.")
                        Label(store.usage.sawClose ? "Close signal received today" : "No close signal yet today",
                              systemImage: store.usage.sawClose ? "checkmark.circle" : "clock")
                    }
                }.navigationTitle("Shared time").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { showHow = false } }
            }.presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private var dial: some View {
        Spacer(minLength: 15)
        ZStack {
            if !size.isAccessibilitySize {
                Graduations(fraction: fraction, color: accent, round: true)
                    .aspectRatio(1, contentMode: .fit).frame(maxWidth: 316)
            }
            VStack(spacing: 0) {
                apps.padding(.top, 18)
                time(94, .light)
                info
            }
        }
        Spacer(minLength: 14)
        HStack {
            Text(step).font(.subheadline.weight(.semibold)).foregroundStyle(accent)
            Spacer()
            edit
        }
        VStack(alignment: .leading, spacing: 6) {
            Text(next).font(.largeTitle.weight(.medium))
            Text(after).font(.body).foregroundStyle(.white.opacity(0.76))
        }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading).padding(.bottom, 12)
    }
    @ViewBuilder private var daybook: some View {
        Spacer(minLength: 24)
        VStack(alignment: .leading, spacing: 0) {
            Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.subheadline.weight(.medium)).foregroundStyle(accent)
            Text("This morning").font(.system(size: 51, design: .serif)).tracking(-1.8).lineLimit(1).minimumScaleFactor(0.5)
            Divider().padding(.vertical, 23)
            let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            row {
                time(75, .regular, .serif).foregroundStyle(accent)
                if !size.isAccessibilitySize { Spacer() }
                VStack(alignment: .leading, spacing: 0) { apps; info }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
        Spacer(minLength: 24)
        VStack(spacing: 0) {
            entry(1, "WHOOP Journal", journal.done(now), first)
            entry(2, "Mirror photo", mirror.done(now), !first)
        }.multilineTextAlignment(.leading)
        Spacer(minLength: 20)
    }
    private func entry(_ index: Int, _ title: String, _ finished: Bool, _ current: Bool) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(finished ? "✓" : "0\(index)").font(.body.monospacedDigit()).foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(.title2, design: .serif, weight: .medium))
                    Text(finished ? "Done" : current ? "Up next" : "After 2 more minutes").font(.subheadline)
                        .foregroundStyle(current ? accent : layout.ink.opacity(0.72))
                }
                Spacer()
                if current { edit }
            }.padding(.vertical, 17)
        }
    }
    @ViewBuilder private var sunrise: some View {
        VStack(spacing: 0) {
            apps
            time(108, .thin)
            info
        }.padding(.top, 24)
        Spacer(minLength: 88)
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 8) {
                Text(step).font(.subheadline.weight(.semibold))
                Text(next).font(.system(.largeTitle, design: .serif, weight: .medium))
                Text(after).font(.body)
            }.multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            edit
        }.padding(.bottom, 12)
    }
    @ViewBuilder private var pace: some View {
        Spacer(minLength: 24)
        VStack(alignment: .leading, spacing: 4) {
            Text("INSTAGRAM + TIKTOK").font(.body.monospaced().weight(.medium))
            time(152, .black).fontWidth(.condensed).foregroundStyle(accent)
            Graduations(fraction: fraction, color: accent, round: false).frame(height: 37)
            HStack {
                info
                Spacer()
                Text(first ? "/ 5:00" : "/ 2:00").font(.body.monospaced())
            }
        }
        Spacer(minLength: 32)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(first ? "01 / 02" : "02 / 02").font(.body.monospaced().weight(.bold)).foregroundStyle(accent)
                Spacer()
                edit
            }
            Text(next.uppercased()).font(.system(size: 38, weight: .black)).fontWidth(.compressed)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(after).foregroundStyle(.white.opacity(0.8)).font(.body)
        }.multilineTextAlignment(.leading).padding(.bottom, 14)
    }
    @ViewBuilder private var lookingGlass: some View {
        Spacer(minLength: 18)
        ZStack {
            Capsule().fill(LinearGradient(stops: [.init(color: Color(rgb: 0xA2C1BB), location: 0),
                                                  .init(color: Color(rgb: 0xF9F5DE), location: 0.56),
                                                  .init(color: Color(rgb: 0xEECBAF), location: 1)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.16), radius: 17, x: 4, y: 12)
                .overlay(Capsule().strokeBorder(.white.opacity(0.84), lineWidth: 2))
            VStack(spacing: 0) {
                Image(systemName: "sunrise").font(.system(size: 33, weight: .light)).padding(.bottom, 14)
                time(82, .regular, .serif)
                apps
                info
            }.padding(.horizontal, 14).padding(.vertical, 42)
        }.frame(maxWidth: 261, minHeight: 310, maxHeight: 356)
        Spacer(minLength: 18)
        HStack(spacing: 0) {
            Text(next).font(.system(.title, design: .serif, weight: .medium))
            edit
        }.padding(.leading, 36)
        Text(after).font(.subheadline).padding(.top, 2).padding(.bottom, 13)
    }
}
