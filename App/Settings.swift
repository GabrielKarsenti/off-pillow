import SwiftUI

struct SettingsView: View {
    @AppStorage("wakeLayout") private var style = WakeLayout.lake.rawValue
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("nickname") private var nickname = ""
    @AppStorage("bedroom") private var bedroom = true
    @State private var appStats = false
    @AppStorage("controlGlassTint") private var glassTint = 0.35
    @AppStorage("motion") private var motion = true
    @AppStorage("haptics") private var haptics = true
    @AppStorage("coast") private var coast = false
    @AppStorage("skyMinutes") private var skyMinutes = -1
    @AppStorage("sunrise") private var sunrise = 390
    @AppStorage("sunset") private var sunset = 1080
    @State private var studio = false
    @State private var help = false
    @State private var guide = false
    let light: Light

    var current: Light {
        Light(
            minute: skyMinutes < 0 ? LocalDay.minute(store.now) : skyMinutes,
            sunrise: sunrise, sunset: sunset, tint: light.tint, coast: coast)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        studio = true
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            GeometryReader { geo in
                                Lake(light: current, moving: false)
                                    .frame(width: max(0, geo.size.width), height: max(0, geo.size.width) * 2.03)
                                    .offset(y: -geo.size.width * 0.60)
                            }.clipped()
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Daylight").font(.heading(28)).tracking(-0.9)
                                    Text(skyMinutes < 0 ? "Follows local time" : "Fixed at \(skyMinutes.asClock)")
                                        .font(.subheadline.weight(.medium))
                                }
                                Spacer()
                                Image(systemName: "slider.horizontal.3").circleButton()
                            }.padding(17)
                        }.foregroundStyle(.white).frame(height: 167).clipShape(RoundedRectangle(cornerRadius: 26))
                    }.buttonStyle(.plain).listRowInsets(EdgeInsets()).accessibilityLabel("Customize daylight")
                }.listRowBackground(Color.clear)
                Section("Photo privacy") {
                    NavigationLink("Mirror recap and storage") { MirrorRecap() }
                }
                Section("Personalize") {
                    if store.bathroomFlow {
                        Picker("Wake screen", selection: $style) {
                            ForEach(WakeLayout.allCases, id: \.rawValue) { style in
                                Text(style.name).tag(style.rawValue)
                            }
                        }
                    }
                    HStack {
                        Text("First name")
                        Spacer()
                        TextField("Optional", text: $nickname).multilineTextAlignment(.trailing)
                            .textContentType(.givenName).autocorrectionDisabled()
                            .onChange(of: nickname) {
                                if nickname.count > 22 { nickname = String(nickname.prefix(22)) }
                            }
                    }
                    HStack(spacing: 15) {
                        Text("Glass tint")
                        Slider(value: $glassTint, in: 0...1).accessibilityLabel("Glass tint")
                        Image(systemName: "sunrise.fill").foregroundStyle(Color.apricot).circleButton()
                            .accessibilityHidden(true)
                    }
                    Toggle("Bedroom curtains", isOn: $bedroom)
                    Toggle("Animate the scenery", isOn: $motion)
                    Toggle("Timer and check-in haptics", isOn: $haptics)
                    #if BRUSH_LIVE
                    Toggle(
                        "Lock Screen timers",
                        isOn: Binding(get: { store.liveEnabled }, set: { store.setLiveTimers($0) }))
                    if let issue = store.liveIssue {
                        LiveIssue(issue: issue)
                    }
                    #endif
                }
                Section {
                    #if SCREEN_TIME
                    Button(store.enabled ? "Edit allowed apps" : "Set up app blocking", systemImage: "lock") {
                        dismiss()
                        store.requestGate()
                    }
                    if store.enabled { Button("Turn off blocking", role: .destructive) { store.disableGate() } }
                    #else
                    Button("App activity", systemImage: "chart.bar.xaxis") { appStats = true }
                    Button {
                        help = true
                    } label: {
                        HStack {
                            Label("App redirects", systemImage: "arrow.triangle.branch")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                    }
                    #endif
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        HStack {
                            Label("Notifications", systemImage: "bell")
                            Spacer()
                            Text(status).font(.subheadline).foregroundStyle(.secondary)
                            Image(systemName: "arrow.up.right").font(.caption.bold())
                        }
                    }
                    Button {
                        guide = true
                    } label: {
                        HStack {
                            Label("How stats work", systemImage: "chart.bar")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                    }
                }.foregroundStyle(.white)
                if store.list.contains(where: { $0.proof == .photo && $0.active }) { PhotoStatus() }
                Section("Privacy") {
                    Label(
                        "Photo checks run on this iPhone. Only mirror photos you opt in to keep are saved.", systemImage: "camera"
                    )
                    Label("The landscape uses your clock. No location permission is needed.", systemImage: "clock")
                    Label("Routine history and notes are stored on this iPhone.", systemImage: "lock")
                }.font(.subheadline)
                Section {
                    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
                    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
                    Text("Off Pillow \(version) (\(build))").font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }.listRowBackground(Color.clear)
            }.navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(isPresented: $studio) { SkyStudio(light: current) }
                .sheet(isPresented: $guide) { StatsGuide() }
                #if !SCREEN_TIME
            .sheet(isPresented: $help) { AutomationHelp(habits: store.list) }
            .sheet(isPresented: $appStats) { AppDashboard(light: current) }
                #endif
        }
    }
    var status: String {
        switch store.alertStatus {
        case .authorized, .ephemeral, .provisional: "On"
        case .denied: "Off"
        default: "Settings"
        }
    }
}

#if BRUSH_LIVE
struct LiveIssue: View {
    let issue: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(issue).foregroundStyle(Color.apricot)
            if issue == LiveTimers.permissionHint, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Off Pillow settings", destination: url).buttonStyle(.glass)
            }
        }.font(.footnote.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif

struct SkyStudio: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @AppStorage("controlGlassTint") private var glassTint = 0.35
    @AppStorage("motion") private var motion = true
    @AppStorage("skyMinutes") private var skyMinutes = -1
    @AppStorage("sunrise") private var sunrise = 390
    @AppStorage("sunset") private var sunset = 1080
    @State private var live = true
    @State private var playing = false
    @AppStorage("coast") private var savedCoast = false
    @State private var coast: Bool
    @State private var minute: Double
    @State private var rise: Int
    @State private var set: Int
    let light: Light
    init(light: Light) {
        self.light = light
        _minute = State(initialValue: Double(light.minute))
        _coast = State(initialValue: light.coast)
        _rise = State(initialValue: light.sunrise)
        _set = State(initialValue: light.sunset)
    }
    private var scene: Light {
        Light(minute: Int(minute), sunrise: rise, sunset: set, tint: light.tint, coast: coast)
    }
    private func preview(_ value: Double) {
        playing = false
        minute = value
    }
    private func playDay() async {
        guard playing, motion, !reduce, phase == .active else { return }
        let start = ContinuousClock.now
        let origin = minute
        while playing && !Task.isCancelled {
            let elapsed = start.duration(to: .now).components
            let fraction = (Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18) / 18
            if fraction >= 1 {
                preview(origin)
                return
            }
            minute = floor((origin + fraction * 1440).truncatingRemainder(dividingBy: 1440))
            do { try await Task.sleep(for: .milliseconds(65)) } catch { return }
        }
    }
    var body: some View {
        ZStack {
            Lake(light: scene, moving: motion)
            GeometryReader { geo in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 15) {
                        HStack {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "xmark").circleButton()
                            }
                            .accessibilityLabel("Cancel")
                            Spacer()
                            Text("Daylight").font(.headline)
                            Spacer()
                            Button {
                                sunrise = rise
                                sunset = set
                                skyMinutes = live ? -1 : Int(minute)
                                savedCoast = coast
                                dismiss()
                            } label: {
                                Image(systemName: "checkmark").font(.headline).circleButton()
                            }
                            .accessibilityLabel("Save daylight")
                        }.buttonStyle(.plain)
                        VStack(spacing: 3) {
                            Label(scene.name, systemImage: scene.symbol).font(.subheadline.weight(.semibold))
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(scene.name)
                                .accessibilityIdentifier("daylightPhase")
                            Text(Int(minute).asClock).font(.heading(42)).tracking(-1.5).monospacedDigit()
                        }
                        Picker("Landscape", selection: $coast) {
                            Text("Alpine lake").tag(false)
                            Text("Coast").tag(true)
                        }.pickerStyle(.segmented).frame(maxWidth: 245)
                        Spacer(minLength: 100)
                        VStack(spacing: 12) {
                            HStack {
                                Text("Preview the day").font(.headline)
                                Spacer()
                                if motion && !reduce {
                                    Button {
                                        playing.toggle()
                                    } label: {
                                        Image(systemName: playing ? "pause.fill" : "play.fill")
                                            .font(.footnote.weight(.semibold)).frame(width: 34, height: 30)
                                            .glassEffect(.regular.interactive())
                                            .frame(minWidth: 40, minHeight: 36).contentShape(Rectangle())
                                    }.buttonStyle(.plain).accessibilityLabel(
                                        playing ? "Pause day preview" : "Play day preview")
                                }
                                Button("Now") { preview(Double(LocalDay.minute(store.clock))) }
                                    .font(.subheadline.bold()).buttonStyle(.glass).controlSize(.small)
                            }
                            DaylightScrubber(
                                minute: Binding(get: { minute }, set: preview), scene: scene, playing: playing)
                            HStack {
                                moment("Dawn", "sunrise.fill", rise)
                                moment("Noon", "sun.max.fill", 720)
                                moment("Dusk", "sunset.fill", set)
                                moment("Night", "moon.stars.fill", 1340)
                            }
                            Divider()
                            Toggle("Follow local time", isOn: $live).font(.body.weight(.medium))
                            if live {
                                HStack {
                                    time("Dawn", minutes: $rise, hours: 4...10)
                                    Spacer()
                                    time("Dusk", minutes: $set, hours: 15...22)
                                }
                            }
                            Text(
                                live
                                    ? "Previewing the sky only. Your routine times stay the same."
                                    : "The sky will stay at \(Int(minute).asClock). Your routine times stay the same."
                            )
                            .font(.footnote).foregroundStyle(.white.opacity(0.77))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }.padding(18).panel(31)
                    }.padding(.top, 20).padding(.bottom, 18).padding(.horizontal, 16).frame(
                        minHeight: max(0, geo.size.height))
                }.scrollBounceBehavior(.basedOnSize)
            }
        }.onAppear { live = skyMinutes < 0 }.foregroundStyle(.white)
            .presentationDragIndicator(.visible)
            .task(id: playing) { await playDay() }
            .onChange(of: phase) { if phase != .active { playing = false } }
            .onChange(of: reduce) { if reduce { playing = false } }
            .onChange(of: live) { playing = false }
    }
    func moment(_ name: String, _ symbol: String, _ value: Int) -> some View {
        Button {
            preview(Double(value))
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.headline)
                Text(name).font(.caption.weight(.medium))
            }.frame(maxWidth: .infinity, minHeight: 49)
                .background(
                    .white.opacity(value == Int(minute) ? 0.23 : 0.07), in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
    }
    func time(_ name: String, minutes: Binding<Int>, hours: ClosedRange<Int>) -> some View {
        Menu {
            ForEach(Array(stride(from: hours.lowerBound * 60, through: hours.upperBound * 60, by: 15)), id: \.self)
            { m in
                Button {
                    minutes.wrappedValue = m
                    preview(Double(m))
                } label: {
                    Label(m.asClock, systemImage: minutes.wrappedValue == m ? "checkmark" : "clock")
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(name)
                Text(minutes.wrappedValue.asClock).fontWeight(.semibold).foregroundStyle(Color.mist)
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }.font(.subheadline).frame(minHeight: 40)
        }.buttonStyle(.plain)
    }
}
