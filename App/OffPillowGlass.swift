import Combine
import SwiftUI
import UIKit

/// The personal build and the simulator used to develop it share this identifier.
/// The signing profiles for the app and extension are checked separately at install.
enum OffPillowDevice {
    static let isSupported: Bool = {
        #if targetEnvironment(simulator)
        let machine = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
        #else
        var info = utsname()
        guard uname(&info) == 0 else { return false }
        let machine = withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
        #endif
        return machine == "iPhone18,1"
    }()
}

/// Adapted from No Flow Zone's Theme.swift. Keep the scroll indication outside
/// Observation so the animated artwork alone responds to scroll phase changes.
final class ArtworkScrollActivity {
    let scrolling = CurrentValueSubject<Bool, Never>(false)
    static let never = ArtworkScrollActivity()
}
private struct ArtworkScrollActivityKey: EnvironmentKey {
    static let defaultValue = ArtworkScrollActivity.never
}
extension EnvironmentValues {
    var artworkScrollActivity: ArtworkScrollActivity {
        get { self[ArtworkScrollActivityKey.self] }
        set { self[ArtworkScrollActivityKey.self] = newValue }
    }
}
private struct ArtworkScrollPause: ViewModifier {
    @Environment(\.artworkScrollActivity) private var activity
    func body(content: Content) -> some View {
        content.onScrollPhaseChange { _, phase in
            if activity.scrolling.value != phase.isScrolling { activity.scrolling.send(phase.isScrolling) }
        }.onDisappear {
            if activity.scrolling.value { activity.scrolling.send(false) }
        }
    }
}
extension View {
    func pausesArtworkWhileScrolling() -> some View { modifier(ArtworkScrollPause()) }
}

/// No Flow Zone's NavigationTabGlass, NFZGlassGroup and the paired hairline
/// and top glint of NFZGlassSurface, tuned for the lake's darker palette.
struct PillowGlassGroup<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        if reduceTransparency { content } else { GlassEffectContainer(spacing: 6) { content } }
    }
}

private struct PillowControlGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("controlGlassTint") private var tint = 0.35
    @ViewBuilder func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content.background(Color(rgb: 0x102837), in: Capsule())
                .overlay { Capsule().strokeBorder(.white.opacity(0.42), lineWidth: 1).allowsHitTesting(false) }
        } else {
            let amount = min(1, max(0, tint))
            let material = Color.lakeInk.opacity(0.12 + 0.48 * amount)
            content.glassEffect(.clear.tint(material).interactive(), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.mist.opacity(0.13), lineWidth: 1)
                        .overlay {
                            Capsule().strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.54), .white.opacity(0)],
                                    startPoint: .top, endPoint: .center), lineWidth: 1.0)
                        }.allowsHitTesting(false)
                }
        }
    }
}
extension View {
    func controlGlass() -> some View { modifier(PillowControlGlass()) }
}

struct AddRoutineButton: View {
    @Environment(BrushStore.self) private var store
    var body: some View {
        Button {
            store.sheet = .edit(Habit())
        } label: {
            Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).circleButton()
        }.buttonStyle(.plain).accessibilityLabel("Add routine")
    }
}
