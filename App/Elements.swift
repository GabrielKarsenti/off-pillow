import SwiftUI

extension Font {
    static func heading(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .serif) }
    static func numeral(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
}

struct GlassSurface: ViewModifier {
    var radius: CGFloat
    var shade: Double
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if reduce || contrast == .increased {
            content.background(Color(rgb: 0x102837), in: shape)
                .overlay(shape.stroke(.white.opacity(0.24), lineWidth: 0.8))
        } else {
            content.glassEffect(.regular.tint(.black.opacity(shade)), in: shape)
        }
    }
}

extension View {
    func panel(_ radius: CGFloat = 28, shade: Double = 0.17) -> some View {
        modifier(GlassSurface(radius: radius, shade: shade))
    }
    func circleButton(size: CGFloat = 44) -> some View {
        frame(width: size, height: size).contentShape(Circle())
            .controlGlass()
    }
    func smallHeading() -> some View {
        font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PrimaryButton: View {
    let label: String
    let icon: String
    var color: Color = .pearl
    var busy = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if busy {
                    ProgressView().tint(Color.lakeInk)
                } else {
                    Image(systemName: icon).font(.body.weight(.semibold))
                }
                Text(label).font(.headline).lineLimit(2).minimumScaleFactor(0.82)
            }.frame(maxWidth: .infinity).padding(.horizontal, 6)
                .frame(minHeight: 55).foregroundStyle(Color.lakeInk).contentShape(Capsule())
        }.buttonStyle(.plain)
            .background(color, in: Capsule()).glassEffect(.clear.interactive(), in: Capsule())
            .disabled(busy).accessibilityLabel(label)
    }
}

struct Toothbrush: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func inset(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
            p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r))
        }
        inset(13.4, 1, 4.5, 30, 2.25)
        inset(12.6, 15, 6.1, 16.2, 3)
        for i in 0..<4 { inset(7.3, 1.9 + CGFloat(i) * 2.45, 5.4, 1.75, 0.7) }
        let factor = min(rect.width, rect.height) / 32
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: factor, y: factor).rotated(by: 0.64).translatedBy(x: -15.5, y: -16)
        return p.applying(transform)
    }
}

struct HabitGlyph: View {
    var symbol: String
    var tint: Int
    var size: CGFloat = 48
    var body: some View {
        let accent = Color.accent(tint)
        ZStack {
            Circle().fill(
                LinearGradient(
                    colors: [accent.opacity(0.32), accent.opacity(0.1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(accent.opacity(0.22), lineWidth: 0.7)
            if symbol == "mouth.fill" {
                Toothbrush().frame(width: size * 0.61, height: size * 0.61)
            } else {
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: .medium))
            }
        }.frame(width: size, height: size).foregroundStyle(accent).accessibilityHidden(true)
    }
}

struct Heading: View {
    let title: String
    var caption: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.heading(39)).tracking(-1.35).minimumScaleFactor(0.68).lineLimit(1)
            if let caption {
                Text(caption).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.84))
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HabitFilter: View {
    @Environment(BrushStore.self) private var store
    var body: some View {
        let labels = store.titles
        Menu {
            Button {
                store.filterID = nil
            } label: {
                Label("All routines", systemImage: store.filterID == nil ? "checkmark" : "square.grid.2x2")
            }
            ForEach(labels) { item in
                Button {
                    store.filterID = item.id
                } label: {
                    Label(item.title, systemImage: store.filterID == item.id ? "checkmark" : item.symbol)
                }
            }
        } label: {
            HStack(spacing: 7) {
                Text(labels.first { $0.id == store.filterID }?.title ?? "All routines")
                    .font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.tail)
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }.padding(.horizontal, 14).frame(minHeight: 43)
                .glassEffect(.regular.interactive())
        }.buttonStyle(.plain).accessibilityLabel("Filter routines")
    }
}

struct DayMark: View {
    let visits: [Visit]
    let now: Date
    var size: CGFloat = 32
    var highlight = false
    var selected = false
    var label: String
    var check = false
    var planned = 0
    var body: some View {
        let finished = visits.filter { $0.completed != nil }.count
        let full = !visits.isEmpty && visits.count == finished && planned == 0
        let missed = visits.contains { $0.missed(now) }
        let progress = CGFloat(finished) / CGFloat(max(1, visits.count + planned))
        ZStack {
            if selected {
                Circle().fill(Color.pearl)
            } else if full {
                Circle().fill(Color.mist.opacity(check ? 0.95 : 0.24))
            } else if !visits.isEmpty {
                Circle().fill(.white.opacity(0.09))
            }
            if !selected {
                if !full && !visits.isEmpty {
                    Circle().strokeBorder(
                        missed ? Color.apricot.opacity(0.7) : Color.white.opacity(0.36), lineWidth: 1.2)
                }
                if progress > 0 && !full {
                    Circle().inset(by: 1).trim(from: 0, to: progress)
                        .stroke(Color.mist, style: StrokeStyle(lineWidth: 2.6, lineCap: .round)).rotationEffect(
                            .degrees(-90))
                }
                if highlight { Circle().strokeBorder(.white, lineWidth: 1.45) }
            }
            if full && check {
                Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(Color.lakeInk)
            } else {
                Text(label).font(.system(size: size * 0.415, weight: .semibold, design: .rounded))
                    .foregroundStyle(
                        selected
                            ? Color.lakeInk
                            : full ? Color.mist : visits.isEmpty && !highlight ? .white.opacity(0.62) : .white)
            }
            if planned > 0 {
                Circle().fill(selected ? Color.lakeInk : Color.white.opacity(0.78)).frame(width: 3).offset(
                    y: size * 0.32)
            }
        }.frame(width: size, height: size)
    }
}

extension Array where Element == Visit {
    func statusText(at time: Date) -> String {
        if isEmpty { return "No records" }
        let complete = filter { $0.completed != nil }.count
        let misses = filter { $0.missed(time) }.count
        let countText = "\(complete) of \(count) complete"
        return misses > 0 ? "\(countText), \(misses) missed" : countText
    }
}
