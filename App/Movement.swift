import AVFoundation
import CoreMotion
import SwiftUI
import VisionKit

@MainActor @Observable private final class WalkSession {
    var steps = 0
    var issue: String?
    var began: Date?
    @ObservationIgnored private var sensor: CMPedometer?
    @ObservationIgnored private var ticket = UUID()
    func begin(at now: Date) {
        stop()
        steps = 0
        issue = nil
        #if DEBUG && targetEnvironment(simulator)
        if TestScene.fakeHardware {
            began = now
            return
        }
        #endif
        guard CMPedometer.isStepCountingAvailable() else {
            issue = "Step counting needs a supported iPhone. You can change the first stop in your wake plan."
            return
        }
        guard CMPedometer.authorizationStatus() != .denied && CMPedometer.authorizationStatus() != .restricted
        else {
            issue = "Allow Motion & Fitness in Settings, then start again."
            return
        }
        began = now
        let current = ticket
        // Even stopping an unused pedometer can request permission. Create
        // it only after an explicit Start walking tap, never for a scan.
        let sensor = CMPedometer()
        self.sensor = sensor
        sensor.startUpdates(from: Date()) { [weak self] data, error in
            let value = data?.numberOfSteps.intValue
            Task { @MainActor [weak self] in
                guard let self, self.ticket == current else { return }
                guard error == nil, let value else {
                    self.stop()
                    self.issue = "Steps are unavailable. Check Motion & Fitness in Settings and try again."
                    return
                }
                self.steps = max(self.steps, value)
            }
        }
    }
    func stop() {
        ticket = UUID()
        sensor?.stopUpdates()
        sensor = nil
        began = nil
    }
}

private struct ScannerController: UIViewControllerRepresentable {
    let handle: (String) -> Bool
    let failed: () -> Void
    @MainActor final class Delegate: NSObject, DataScannerViewControllerDelegate {
        var owner: ScannerController
        var finished = false
        init(_ owner: ScannerController) { self.owner = owner }
        func dataScanner(
            _ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for case .barcode(let barcode) in added {
                guard !finished, let raw = barcode.payloadStringValue, !raw.isEmpty else { continue }
                if owner.handle(raw) {
                    finished = true
                    scanner.stopScanning()
                    break
                }
            }
        }
        func dataScanner(
            _ scanner: DataScannerViewController,
            becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable
        ) {
            if !finished { owner.failed() }
        }
    }
    func makeCoordinator() -> Delegate { Delegate(self) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode()], qualityLevel: .balanced,
            recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isGuidanceEnabled: true,
            isHighlightingEnabled: true)
        controller.delegate = context.coordinator
        DispatchQueue.main.async { [weak controller] in
            guard let controller, controller.delegate != nil else { return }
            do { try controller.startScanning() } catch { failed() }
        }
        return controller
    }
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.owner = self
    }
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Delegate) {
        controller.delegate = nil
        controller.stopScanning()
    }
}

struct CodeScan: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ready = false
    @State private var issue: String?
    @State private var wrong = false
    let pairing: Bool
    let handle: (String) -> Bool
    private func received(_ payload: String) -> Bool {
        guard handle(payload) else {
            wrong = true
            return false
        }
        dismiss()
        return true
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(
                    wrong
                        ? "That’s a different code. Try the paired one."
                        : pairing
                            ? "Use something you leave by your first stop, like the barcode on your toothpaste."
                            : "Point the camera at your paired barcode or QR code."
                )
                .font(.headline).foregroundStyle(wrong ? Color.apricot : Color.white).frame(
                    maxWidth: .infinity, alignment: .leading)
                if let issue {
                    ContentUnavailableView(
                        "Camera unavailable", systemImage: "camera.fill", description: Text(issue))
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open Settings", destination: url).buttonStyle(.glass)
                    }
                } else if ready {
                    ScannerController(
                        handle: received, failed: { issue = "Try the camera again, or use the travel walk." }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 29))
                } else {
                    #if DEBUG && targetEnvironment(simulator)
                    if TestScene.fakeHardware {
                        Button("Fixture wrong code") { _ = received("other") }
                        Button("Fixture paired code") { _ = received("fixture-marker") }
                    } else {
                        ProgressView()
                    }
                    #else
                    ProgressView()
                    #endif
                    Spacer()
                }
                Label(
                    "Off Pillow keeps a fingerprint of the code on this device. It never follows scanned links.",
                    systemImage: "lock.fill"
                )
                .font(.footnote).foregroundStyle(.secondary)
            }.padding(20).navigationTitle(pairing ? "Pair a code" : "Scan your code").navigationBarTitleDisplayMode(
                .inline
            )
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                #if DEBUG && targetEnvironment(simulator)
                if TestScene.fakeHardware { return }
                #endif
                guard DataScannerViewController.isSupported, UIImagePickerController.isSourceTypeAvailable(.camera)
                else {
                    issue = "Live scanning requires a supported iPhone with a camera."
                    return
                }
                guard await AVCaptureDevice.requestAccess(for: .video), DataScannerViewController.isAvailable else {
                    issue = "Allow camera access in Settings and try again."
                    return
                }
                ready = true
            }
        }
    }
}

struct FirstStopView: View {
    let plan: MorningPlan
    let habit: Habit
    let light: Light
    let practice: Bool
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var session = WalkSession()
    @State private var travel = false
    @State private var scan = false
    @State private var scanStart = Date()
    @State private var matched = false
    @State private var done = false
    @State private var problem: String?
    @AppStorage("haptics") private var haptics = true
    private var walking: Bool { travel || plan.method == .walk }
    private var target: Int { travel ? MorningPlan.travelSteps : plan.steps }
    private var showTask: Bool { done || plan.method == .direct }
    private var title: String {
        if showTask { return habit.title }
        return walking ? "Walk to \(plan.destination)" : "Find your code"
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if practice {
                            Label(
                                "Rehearsal only. Your check-in and redirects won’t change.",
                                systemImage: "play.circle.fill"
                            )
                            .font(.subheadline.weight(.medium)).padding(15).frame(
                                maxWidth: .infinity, alignment: .leading
                            ).panel(23)
                        }
                        Text(title).font(.heading(37)).tracking(-1).fixedSize(horizontal: false, vertical: true)
                        if showTask {
                            preview
                        } else if walking {
                            walk
                        } else {
                            Image(systemName: "barcode.viewfinder").font(.system(size: 84, weight: .light))
                                .frame(maxWidth: .infinity, minHeight: 160).foregroundStyle(Color.pearl)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .leading, spacing: 14) {
                            if let problem {
                                Text(problem).foregroundStyle(Color.apricot)
                                PrimaryButton(label: "Back to Wake", icon: "arrow.left") { dismiss() }
                            } else if showTask {
                                Text("In a real morning, finish this task to check in.").font(.subheadline)
                                PrimaryButton(label: "End rehearsal", icon: "checkmark") { dismiss() }
                            } else {
                                Label("Next · \(habit.title)", systemImage: habit.proof.symbol).font(.headline)
                                if walking {
                                    walkControls
                                } else {
                                    Text("At \(plan.destination), scan the code you paired.").font(.subheadline)
                                    PrimaryButton(label: "Scan code", icon: "barcode.viewfinder") {
                                        scanStart = store.clock
                                        scan = true
                                    }
                                }
                                if plan.method == .scan {
                                    Button {
                                        session.stop()
                                        session.steps = 0
                                        session.issue = nil
                                        travel.toggle()
                                    } label: {
                                        Text(
                                            travel
                                                ? "Use paired code"
                                                : "Away from home? Walk \(targetForTravel) steps"
                                        )
                                        .font(.subheadline.weight(.medium)).frame(
                                            maxWidth: .infinity, minHeight: 44)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }.padding(18).panel(30, shade: 0.25)
                    }.frame(maxWidth: .infinity, minHeight: max(0, geo.size.height - 42), alignment: .topLeading)
                        .padding(20)
                }.scrollIndicators(.hidden)
            }
            .background {
                ZStack {
                    Lake(light: light, moving: false)
                    Color.lakeInk.opacity(0.36).ignoresSafeArea()
                }
            }
            .navigationTitle(practice ? "Try your route" : "First stop").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(
                isPresented: $scan,
                onDismiss: {
                    guard matched else { return }
                    if !practice && problem == nil { dismiss() }
                }
            ) {
                CodeScan(pairing: false) { payload in
                    let signal = MorningEvidence.code(payload)
                    guard plan.accepts(signal) else { return false }
                    matched = true
                    complete(signal, since: scanStart)
                    return true
                }
            }
            .onChange(of: session.steps) {
                guard let start = session.began, session.steps >= target, !done else { return }
                let signal = travel ? MorningEvidence.away(session.steps) : .steps(session.steps)
                session.stop()
                complete(signal, since: start)
                if !practice && problem == nil { dismiss() }
            }
            .onDisappear { session.stop() }
            .sensoryFeedback(.success, trigger: done) { _, value in value && haptics }
        }
    }
    private var targetForTravel: Int { MorningPlan.travelSteps }
    private func complete(_ evidence: MorningEvidence, since start: Date) {
        guard plan.accepts(evidence) else { return }
        if practice || store.reachStop(plan: plan, evidence: evidence, start: start) {
            done = true
        } else {
            problem = "Your routine or its scheduled day changed. Start this step again."
        }
    }
    private var preview: some View {
        VStack(alignment: .leading, spacing: 14) {
            if done {
                Label("First stop reached", systemImage: "checkmark.circle.fill").foregroundStyle(Color.mist)
            }
            HabitGlyph(symbol: habit.symbol, tint: habit.color, size: 65)
            Text(
                habit.proof == .photo
                    ? habit.photoInstructions
                    : habit.proof == .timer
                        ? "Finish a \(habit.duration.durationText) timer." : "Mark this task complete."
            )
            .font(.body.weight(.medium))
            Text("Task preview · \(habit.proof.rawValue)").font(.subheadline).foregroundStyle(.secondary)
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading).panel(27, shade: 0.22)
    }
    private var walk: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.22), lineWidth: 11)
            Circle().trim(from: 0, to: min(1, CGFloat(session.steps) / CGFloat(target)))
                .stroke(Color.mist, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 5) {
                Image(systemName: "figure.walk").font(.title)
                Text("\(session.steps)").font(.numeral(57)).contentTransition(.numericText())
                Text("of \(target) steps").font(.subheadline.weight(.medium))
            }
        }.frame(width: 224, height: 224).padding(.vertical, 10).frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(session.steps) of \(target) steps")
    }
    @ViewBuilder private var walkControls: some View {
        if let issue = session.issue {
            Text(issue).font(.subheadline).foregroundStyle(Color.apricot)
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url).buttonStyle(.glass)
            }
        }
        if session.began == nil {
            Text(
                travel
                    ? "Take your phone on a \(target)-step walk wherever you are. Your paired code stays saved."
                    : "Take your iPhone with you. Only steps after you start count."
            ).font(.subheadline)
            PrimaryButton(label: "Start walking", icon: "figure.walk") { session.begin(at: store.clock) }
        } else {
            Text("Keep your phone with you. Steps can arrive in batches. You’ll feel a tap if haptics are on.")
                .font(.subheadline)
            Button("Start over", systemImage: "arrow.counterclockwise") { session.begin(at: store.clock) }
                .buttonStyle(.glass)
            #if DEBUG && targetEnvironment(simulator)
            if TestScene.fakeHardware {
                Button("Fixture steps") { session.steps = target - 1 }
                Button("Fixture finish") { session.steps = target }
            }
            #endif
        }
    }
}
