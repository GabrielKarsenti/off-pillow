import SwiftUI

/// Drawn in the same 402 by 874 reference space as the landscape. The
/// drapes move aside with the first check, exposing the whole shoreline.
struct BedroomWindow: View, Animatable {
    var progress: Double
    let light: Light
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        Canvas { context, size in
            let open = min(1, max(0, progress))
            context.scaleBy(x: size.width / 402, y: size.height / 874)
            let warm = light.hour < 8 || light.hour > 16
            let night = light.hour < 5 || light.hour >= 19
            let shadow = Color(rgb: night ? 0x080F25 : warm ? 0x25152F : 0x0E2A45)
            let fabric = Color(rgb: night ? 0x34345B : warm ? 0x804961 : 0x366073)
            let edge = Color(rgb: night ? 0xACB4FF : warm ? 0xFFBE8E : 0xC2E5EE)
            let bottom = 525.0 + 70.0 * open
            context.opacity = 1 - open
            let board = CGRect(x: 0, y: bottom, width: 402, height: 19)
            context.fill(
                Path(board),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: edge.opacity(0.9), location: 0), .init(color: fabric, location: 0.11),
                        .init(color: shadow, location: 0.45), .init(color: fabric, location: 0.52),
                        .init(color: shadow, location: 0.69),
                    ]), startPoint: CGPoint(x: 0, y: bottom), endPoint: CGPoint(x: 0, y: bottom + 19)))
            context.fill(
                Path(CGRect(x: 0, y: bottom + 18, width: 402, height: 350)),
                with: .linearGradient(
                    Gradient(colors: [shadow, shadow.opacity(0.62), shadow.opacity(0.04)]),
                    startPoint: CGPoint(x: 0, y: bottom + 18), endPoint: CGPoint(x: 0, y: bottom + 270)))
            for side in 0...1 {
                var curtain = context
                curtain.translateBy(x: side == 1 ? 402 : 0, y: 0)
                curtain.scaleBy(x: (side == 1 ? -1 : 1) * (1 - open * 0.87), y: 1)
                let gather = side == 0 ? 345.0 : 327.0
                let width = side == 0 ? 59.0 : 56.0
                func seam(_ fraction: Double) -> Path {
                    var p = Path()
                    p.move(to: CGPoint(x: width * fraction, y: -12))
                    p.addCurve(
                        to: CGPoint(x: 21 * fraction, y: gather),
                        control1: CGPoint(x: 63 * fraction, y: 136),
                        control2: CGPoint(x: 55 * fraction, y: gather - 64))
                    p.addCurve(
                        to: CGPoint(x: 43 * fraction, y: bottom + 11),
                        control1: CGPoint(x: 26 * fraction, y: gather + 52),
                        control2: CGPoint(x: 51 * fraction, y: bottom - 29))
                    return p
                }
                var panel = seam(1)
                panel.addLine(to: CGPoint(x: -8, y: bottom + 19))
                panel.addLine(to: CGPoint(x: -8, y: -12))
                panel.closeSubpath()
                curtain.fill(
                    panel,
                    with: .linearGradient(
                        Gradient(colors: [shadow, fabric, fabric.opacity(0.76), shadow]),
                        startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 5, y: bottom)))
                curtain.stroke(seam(1), with: .color(edge.opacity(night ? 0.36 : 0.68)), lineWidth: 1.5)
                for i in 1...4 {
                    let at = Double(i) * 0.216
                    let line = seam(at)
                    var band = curtain
                    band.clip(to: panel)
                    band.addFilter(.blur(radius: 1.6))
                    band.stroke(line, with: .color(shadow.opacity(0.5)), lineWidth: 7.3)
                    band.stroke(seam(at + 0.09), with: .color(edge.opacity(0.17)), lineWidth: 4.2)
                    curtain.stroke(seam(at + 0.09), with: .color(edge.opacity(0.13)), lineWidth: 0.9)
                }
                var tie = Path()
                tie.move(to: CGPoint(x: -2, y: gather + 12))
                tie.addQuadCurve(to: CGPoint(x: 21, y: gather - 1), control: CGPoint(x: 16, y: gather + 13))
                curtain.stroke(
                    tie, with: .color(shadow.opacity(0.77)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                curtain.stroke(tie, with: .color(edge), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                curtain.translateBy(x: 0, y: 3.6)
                curtain.stroke(
                    tie, with: .color(edge.opacity(0.72)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                let cord = Path { p in
                    p.move(to: CGPoint(x: 21, y: gather + 1))
                    p.addQuadCurve(to: CGPoint(x: 32, y: gather + 41), control: CGPoint(x: 34, y: gather + 8))
                }
                curtain.stroke(cord, with: .color(edge), lineWidth: 1.6)
                curtain.fill(
                    Path(ellipseIn: CGRect(x: 29.5, y: gather + 37, width: 5, height: 6)), with: .color(edge))
                var tassel = Path()
                tassel.move(to: CGPoint(x: 32, y: gather + 42))
                tassel.addQuadCurve(to: CGPoint(x: 28, y: gather + 57), control: CGPoint(x: 29, y: gather + 44))
                tassel.addLine(to: CGPoint(x: 37, y: gather + 57))
                tassel.addQuadCurve(to: CGPoint(x: 32, y: gather + 42), control: CGPoint(x: 35, y: gather + 44))
                curtain.fill(tassel, with: .color(edge.opacity(0.84)))
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct WakeLink: View {
    @Environment(BrushStore.self) private var store
    let h: Habit
    var body: some View {
        Button {
            store.showWakePlan()
        } label: {
            HStack(spacing: 7) {
                Image(
                    systemName: store.alarmProblem != nil
                        ? "exclamationmark.triangle.fill" : store.alarmIsSet ? "alarm.fill" : "sunrise.fill"
                )
                .foregroundStyle(Color.apricot)
                Text(h.minutes.asClock).font(.system(.subheadline, design: .rounded, weight: .bold))
                Circle().frame(width: 3, height: 3).opacity(0.75)
                Text("Wake plan").font(.subheadline.weight(.medium))
                Image(systemName: "chevron.right").font(.caption2.bold()).opacity(0.75)
            }.padding(.horizontal, 15).frame(minHeight: 44).controlGlass()
        }.buttonStyle(.plain).accessibilityLabel("Wake plan, \(h.minutes.asClock)").accessibilityIdentifier(
            "wake.plan")
    }
}

struct WakePlanRow: View {
    @Environment(BrushStore.self) private var store
    var body: some View {
        Button {
            store.showWakePlan()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: store.alarmIsSet ? "alarm.fill" : "sunrise.fill")
                    .font(.system(size: 25)).foregroundStyle(Color.apricot)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Wake plan").font(.headline)
                    if let p = store.morning, let h = store.wakeHabit {
                        let first = p.method == .direct ? h.title : p.firstAction
                        Text(h.active ? "\(h.minutes.asClock) · \(first)" : "\(h.title) · Paused").font(
                            .subheadline)
                        if let warning = store.alarmProblem {
                            Text(warning).foregroundStyle(Color.apricot).font(.footnote)
                        } else {
                            Text(store.alarmIsSet ? "Alarm on" : "Alarm off").font(.footnote).foregroundStyle(
                                .white.opacity(0.80))
                        }
                    } else {
                        Text("Choose a task to start your day.").font(.subheadline)
                    }
                }
                Spacer(minLength: 1)
                Image(systemName: "chevron.right").font(.caption.bold())
            }.multilineTextAlignment(.leading).padding(17).panel(26)
        }.buttonStyle(.plain).accessibilityIdentifier("plan.wake")
    }
}

struct StopCard: View {
    @Environment(BrushStore.self) private var store
    let habit: Habit
    let plan: MorningPlan
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("First stop", systemImage: "bed.double.fill").foregroundStyle(Color.apricot)
                Image(systemName: "arrow.right").font(.caption)
                Text(plan.destination).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                Button {
                    store.showWakePlan()
                } label: {
                    Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44).background(
                        .white.opacity(0.10), in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("Edit wake plan")
            }.font(.subheadline.weight(.semibold))
            Text(plan.firstAction).font(.heading(32)).tracking(-0.85)
            HStack(spacing: 9) {
                HabitGlyph(symbol: habit.symbol, tint: habit.color, size: 37)
                Text("Then · \(habit.title)").font(.subheadline.weight(.medium))
            }
            PrimaryButton(label: plan.method == .walk ? "Begin walk" : "Go to scanner", icon: plan.method.icon) {
                _ = store.passFirstStop(habit)
            }
        }.padding(18).panel(32, shade: 0.22)
    }
}

struct FollowUpPrompt: View {
    let visit: Visit
    let trace: MorningTrace
    @Environment(BrushStore.self) private var store
    var body: some View {
        if let when = trace.followDate {
            if let answer = trace.answer {
                Label(answer.text, systemImage: answer == .up ? "sun.max.fill" : "bed.double.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.mist).frame(
                        maxWidth: .infinity, alignment: .leading)
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    if trace.canAnswer(at: store.clock, end: visit.end) {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("Still up?").font(.heading(25))
                            ViewThatFits(in: .horizontal) {
                                HStack { choices }
                                VStack { choices }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    } else if when > store.clock {
                        Label("Still up? · \(when.timeOnly)", systemImage: "clock").font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
    @ViewBuilder var choices: some View {
        ForEach([StayAnswer.up, .back], id: \.rawValue) { answer in
            Button(answer.text) { store.answerMorning(answer, visit: visit) }
                .buttonStyle(.glass).font(.subheadline.weight(.medium)).controlSize(.large)
        }
    }
}
