import ActivityKit
import SwiftUI
import WidgetKit

private let mint = Color(red: 0.65, green: 0.96, blue: 0.87)
private typealias Context = ActivityViewContext<BrushTimerAttributes>

@main struct BrushLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BrushTimerAttributes.self) { context in
            OnLockScreen(context: context)
                .activityBackgroundTint(Color(red: 0.035, green: 0.13, blue: 0.21).opacity(0.95))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(context.attributes.link)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(
                        context.attributes.name,
                        systemImage: context.state.pausedLeft == nil ? "timer" : "pause.fill"
                    )
                    .font(.subheadline.weight(.semibold)).foregroundStyle(mint).lineLimit(1)
                    .minimumScaleFactor(0.78).padding(.leading, 5).padding(.top, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Remaining(context: context).font(.system(.title2, design: .rounded, weight: .semibold))
                        .frame(width: 105).padding(.trailing, 5)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Meter(context: context)
                        Text(detail(context)).font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.8))
                    }.padding(.horizontal, 6).padding(.bottom, 8)
                }
            } compactLeading: {
                Image(systemName: icon(context)).foregroundStyle(mint)
            } compactTrailing: {
                Remaining(context: context).font(.system(.footnote, design: .rounded, weight: .semibold))
                    .foregroundStyle(mint).frame(
                        width: context.state.end.timeIntervalSince(context.state.start) >= 3600 ? 58 : 39)
            } minimal: {
                Image(systemName: icon(context)).foregroundStyle(mint)
            }
            .widgetURL(context.attributes.link).keylineTint(mint)
        }
    }
}

private func icon(_ context: Context) -> String {
    if context.state.pausedLeft != nil { return "pause.fill" }
    return context.isStale ? "timer.circle.fill" : "timer"
}
private func detail(_ context: Context) -> String {
    if context.state.pausedLeft != nil { return "Paused. Tap to resume in Off Pillow." }
    if context.isStale {
        return context.attributes.needsPhoto
            ? "Time’s up. Take your photo in Off Pillow." : "Time’s up. Tap to check in."
    }
    return context.attributes.brushing ? "Tap to see your current section." : "Tap to open the timer in Off Pillow."
}

private struct OnLockScreen: View {
    let context: Context
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: icon(context)).font(.title2.weight(.semibold)).foregroundStyle(mint)
                    .frame(width: 42, height: 42).background(mint.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Off Pillow").font(.caption.weight(.semibold)).foregroundStyle(mint)
                    Text(context.attributes.name).font(.headline).lineLimit(1).minimumScaleFactor(0.72)
                }.layoutPriority(1)
                Spacer(minLength: 2)
                Remaining(context: context)
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .frame(maxWidth: 136)
            }
            Meter(context: context)
            Text(detail(context)).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                .lineLimit(1).minimumScaleFactor(0.75)
        }.foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 17)
    }
}

private struct Remaining: View {
    let context: Context
    var body: some View {
        Group {
            if let left = context.state.pausedLeft {
                Text(
                    left > 3599
                        ? String(format: "%d:%02d:%02d", left / 3600, left / 60 % 60, left % 60)
                        : String(format: "%d:%02d", left / 60, left % 60))
            } else if context.isStale {
                Text("0:00")
            } else {
                Text(timerInterval: context.state.range, countsDown: true)
            }
        }.multilineTextAlignment(.trailing).monospacedDigit().lineLimit(1).minimumScaleFactor(0.64)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
private struct Meter: View {
    let context: Context
    var body: some View {
        Group {
            if context.state.pausedLeft != nil {
                ProgressView(value: context.state.fraction)
            } else if context.isStale {
                ProgressView(value: 1.0)
            } else {
                ProgressView(timerInterval: context.state.range, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }.progressViewStyle(.linear).tint(mint).frame(maxWidth: .infinity)
    }
}
