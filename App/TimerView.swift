import SwiftUI

struct TimerView: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("haptics") private var haptics = true
    let id: UUID
    let light: Light
    let continueWith: (Habit) -> Void
    @State private var reset = false
    @State private var stage = -1
    var body: some View {
        ZStack {
            Lake(light: light, moving: false)
            Color.black.opacity(0.35).ignoresSafeArea()
            if let h = store.list.first(where: { $0.id == id }) {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    let now = store.clock
                    if h.open(now) && !h.done(now) {
                        timer(h, at: now)
                    } else {
                        VStack(spacing: 15) {
                            Text("That routine ended").font(.title2.bold())
                            Button("Back to Wake") { dismiss() }.buttonStyle(.glass)
                        }.padding(25).panel()
                    }
                }
                .confirmationDialog("Reset this timer?", isPresented: $reset, titleVisibility: .visible) {
                    Button("Reset timer", role: .destructive) { store.controlTimer(h, reset: true) }
                }
            }
        }.foregroundStyle(.white).presentationDragIndicator(.visible)
            .sensoryFeedback(.impact(weight: .medium), trigger: stage) { old, new in
                haptics && old >= 0 && new > old
            }
    }
    func timer(_ h: Habit, at now: Date) -> some View {
        let remaining = h.remaining(now)
        let left = remaining ?? Double(h.duration)
        let elapsed = Double(h.duration) - left
        let fraction = elapsed / Double(max(h.duration, 1))
        let finished = left <= 0
        let paused = h.pausedAt != nil && remaining != nil
        let guided = h.hasGuide && h.symbol == "mouth.fill"
        let quarter = min(3, max(0, Int(fraction * 4)))
        let segmentTime = ceil(Double(h.duration) * Double(quarter + 1) / 4 - elapsed)
        let segments = ["Upper right", "Upper left", "Lower left", "Lower right"]
        let heading = finished ? "Time’s up" : guided ? segments[quarter] : paused ? "Paused" : h.title
        let accent = Color.accent(h.color)
        return GeometryReader { size in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    HStack {
                        Text(guided ? "Brushing guide" : "Timer").font(.headline)
                        Spacer()
                        #if BRUSH_LIVE
                        let shown = store.liveIDs.contains(id)
                        Button {
                            store.setLiveTimers(!store.liveEnabled, for: h.id)
                        } label: {
                            Label(
                                shown ? "Live" : store.liveEnabled ? "On" : "Lock Screen",
                                systemImage: store.liveIssue == nil ? "iphone" : "exclamationmark.circle"
                            )
                            .font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.horizontal, 12).frame(height: 44)
                            .foregroundStyle(shown ? Color.mist : .white)
                            .glassEffect(.regular.interactive())
                        }.buttonStyle(.plain)
                            .accessibilityLabel(
                                store.liveEnabled ? "Turn off Lock Screen timers" : "Show timer on Lock Screen")
                        #endif
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark").font(.headline).circleButton()
                        }
                        .buttonStyle(.plain).accessibilityLabel("Close timer")
                    }
                    #if BRUSH_LIVE
                    if let issue = store.liveIssue {
                        LiveIssue(issue: issue).padding(12).panel(16)
                    }
                    #endif
                    Spacer(minLength: 0)
                    VStack(spacing: 7) {
                        Text(heading).font(.heading(36)).tracking(-1.1).multilineTextAlignment(.center)
                            .lineLimit(3).minimumScaleFactor(0.65).contentTransition(.opacity)
                        if guided && !finished {
                            Text(paused ? "Paused" : "\(Int(segmentTime)) sec in this section")
                                .font(.body.weight(.medium)).monospacedDigit()
                        } else if finished {
                            Text(h.hasGuide ? "Take your photo to finish." : "Check in to finish.")
                        }
                    }
                    let ring = max(1, min(size.size.width - 66, max(196, min(size.size.height * 0.38, 302))))
                    ZStack {
                        Circle().fill(.ultraThinMaterial)
                        Circle().fill(Color.lakeInk.opacity(0.38))
                        Circle().strokeBorder(.white.opacity(0.2), lineWidth: 8)
                        Circle().inset(by: 4).trim(from: 0, to: fraction)
                            .stroke(accent, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(
                                .degrees(-90)
                            )
                            .animation(reduce ? nil : .linear(duration: 0.24), value: fraction)
                        VStack(spacing: ring * 0.015) {
                            if guided && !finished {
                                Quadrants(index: quarter, accent: accent)
                                    .frame(width: ring * 0.34, height: ring * 0.24)
                            } else {
                                Image(systemName: finished ? "checkmark" : "timer").font(
                                    .system(size: ring * 0.16, weight: .medium)
                                )
                                .foregroundStyle(accent)
                            }
                            Text(Int(ceil(left)).countdown)
                                .font(.numeral(ring * 0.211)).tracking(-2.5).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.64).frame(width: ring * 0.83)
                            if guided && !finished {
                                Text("\(quarter+1) of 4").font(.subheadline.weight(.medium)).foregroundStyle(accent)
                            }
                        }
                    }.frame(width: ring, height: ring)
                    Spacer(minLength: 3)
                    VStack(spacing: 15) {
                        if finished {
                            PrimaryButton(
                                label: h.hasGuide ? store.action(h) : "Finish timer",
                                icon: h.hasGuide ? "camera.fill" : "checkmark"
                            ) { continueWith(h) }
                        } else {
                            let label = paused ? "Resume" : remaining == nil ? "Start" : "Pause"
                            PrimaryButton(
                                label: label, icon: paused || remaining == nil ? "play.fill" : "pause.fill"
                            ) {
                                store.controlTimer(h)
                            }
                        }
                        HStack(spacing: 15) {
                            Button {
                                reset = true
                            } label: {
                                Label("Reset", systemImage: "arrow.counterclockwise").frame(minHeight: 38)
                            }.disabled(remaining == nil)
                            if h.hasGuide {
                                Spacer()
                                Button {
                                    continueWith(h)
                                } label: {
                                    Label(h.photoAction, systemImage: "camera").frame(
                                        minHeight: 38)
                                }.opacity(finished ? 0 : 1).disabled(finished)
                            }
                        }.padding(.horizontal, 6).font(.subheadline.weight(.medium)).buttonStyle(.plain)
                    }.padding(16).panel(31)
                }.padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 20).frame(
                    minHeight: max(0, size.size.height))
            }.scrollBounceBehavior(.basedOnSize)
        }.onChange(of: finished ? 4 : guided ? quarter : 0, initial: true) { _, next in stage = next }
    }
}

private struct Quadrants: View {
    let index: Int
    let accent: Color
    var body: some View {
        Canvas { c, s in
            for q in 0..<4 {
                let top = q < 2
                let left = q == 0 || q == 3
                for i in 0..<5 {
                    let u = Double(i) / 5.0
                    var t = c
                    let x = s.width * 0.5 + (left ? -1.0 : 1.0) * (s.width * (0.06 + u * 0.45))
                    let y = s.height * 0.5 + (top ? -1.0 : 1.0) * (s.height * (0.35 - 0.28 * u * u))
                    t.translateBy(x: x, y: y)
                    t.rotate(by: .degrees((top == left ? -1.0 : 1.0) * u * 40))
                    let w = s.width * 0.078
                    let h = s.height * 0.225
                    let tooth = Path(
                        roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: w * 0.36)
                    t.fill(tooth, with: .color(q == index ? accent : .white.opacity(q < index ? 0.85 : 0.24)))
                }
            }
        }.accessibilityHidden(true)
    }
}
