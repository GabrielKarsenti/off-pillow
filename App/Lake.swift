import Combine
import SwiftUI

extension Color {
    init(rgb n: Int) {
        self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
    static let pearl = Color(rgb: 0xF7FBF7)
    static let lakeInk = Color(rgb: 0x0A2F3C)
    static let mist = Color(rgb: 0xABF3DF)
    static let apricot = Color(rgb: 0xFFD49C)
    static let routineTints = [
        Color(rgb: 0x9CEEDB), Color(rgb: 0xFFBB91), Color(rgb: 0xCDBBFF), Color(rgb: 0x9CDEFF),
        Color(rgb: 0xFFAEC7), Color(rgb: 0xFFE58D),
    ]
    static func accent(_ index: Int) -> Color { routineTints.indices.contains(index) ? routineTints[index] : .mist }
}

private struct Pigment {
    var r: Double, g: Double, b: Double
    init(_ n: Int) {
        r = Double(n >> 16 & 255)
        g = Double(n >> 8 & 255)
        b = Double(n & 255)
    }
    func mixed(_ other: Pigment, _ fraction: Double) -> Pigment {
        let t = min(1, max(0, fraction))
        var result = self
        result.r += (other.r - r) * t
        result.g += (other.g - g) * t
        result.b += (other.b - b) * t
        return result
    }
    var color: Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
}

struct Light: Equatable {
    let minute: Int
    var sunrise = 390
    var sunset = 1080
    var tint = 0
    var coast = false
    var deepWater: Color { colors[7].color }

    // Map the user's daylight window to a solar clock with sunrise at 6
    // and sunset at 18. Both midnight endpoints use identical colors.
    var hour: Double {
        let m = Double(minute)
        let rise = Double(sunrise)
        let set = Double(sunset)
        if m < rise { return 6 * m / max(1, rise) }
        if m < set { return 6 + 12 * (m - rise) / max(1, set - rise) }
        return 18 + 6 * (m - set) / max(1, 1440 - set)
    }
    var name: String {
        switch hour {
        case 4.8..<6.7: "Dawn"
        case 6.7..<11: "Morning"
        case 11..<14: "Midday"
        case 14..<16.7: "Afternoon"
        case 16.7..<18.3: "Sunset"
        case 18.3..<19.6: "Twilight"
        default: "Night"
        }
    }
    var symbol: String {
        switch hour {
        case 4.8..<6.7: "sunrise.fill"
        case 6.7..<16.7: "sun.max.fill"
        case 16.7..<18.3: "sunset.fill"
        case 18.3..<19.6: "moon.haze.fill"
        default: "moon.stars.fill"
        }
    }
    fileprivate var night: Double { min(1, max(0, (abs(hour - 12) - 5.75) / 1.35)) }
    fileprivate var moonPosition: CGPoint {
        let time = hour < 12 ? hour : hour - 24
        return CGPoint(x: 289 + time * 9, y: 254 + 4.7 * time * time)
    }
    fileprivate var sunPosition: CGPoint {
        return CGPoint(x: 278 + 4.6 * (hour - 12), y: 254 + 72 * pow(abs(hour - 12) / 6, 1.85))
    }
    /// Transition the reflection continuously during twilight.
    fileprivate var orb: CGPoint {
        let t = night * night * (3 - 2 * night)
        let day = sunPosition
        let moon = moonPosition
        return CGPoint(x: day.x + (moon.x - day.x) * t, y: day.y + (moon.y - day.y) * t)
    }
    // Zenith, open sky, horizon, distant peak, shoulder, forest, lake, deep water, light, snow.
    private static let stops: [(Double, [Pigment])] = [
        (0, [0x08132F, 0x1D346B, 0x846FAC, 0x494886, 0x2C3566, 0x101F42, 0x314882, 0x071329, 0xF9F4CE, 0x999ECC]),
        (4, [0x0E163B, 0x304589, 0xD39CAA, 0x6A5D99, 0x34346B, 0x19254F, 0x43588C, 0x0B1531, 0xFFF3DF, 0xB4ABD4]),
        (
            5.25,
            [0x27235F, 0x935F9E, 0xFFBDA1, 0x98699C, 0x664E86, 0x382F5B, 0x985F86, 0x101932, 0xFFD5AF, 0xF6BEB6]
        ),
        (6, [0x524485, 0xF18A85, 0xFFDF96, 0xCB8185, 0x925274, 0x402F57, 0xDA8E88, 0x1B1A3A, 0xFFF4B7, 0xFFDFB6]),
        (
            7.1,
            [0x345E93, 0xE89F88, 0xFFF0BA, 0xBB8895, 0x7E6783, 0x304359, 0x80A4AF, 0x122239, 0xFFFAD3, 0xFFF5D8]
        ),
        (9, [0x185984, 0x73C7DB, 0xFFEBBD, 0x7CAABA, 0x39818A, 0x164655, 0x52ACAF, 0x072D37, 0xFFF8CC, 0xFFF9DF]),
        (
            12.5,
            [0x0D5186, 0x50B5E1, 0xD5F3E4, 0x72AFCA, 0x337D99, 0x0C4555, 0x39ABB7, 0x052939, 0xFFF7CF, 0xF9FFFF]
        ),
        (15, [0x185C86, 0x63BBDA, 0xFFECB9, 0x84A6BD, 0x438592, 0x1A4750, 0x58ACAD, 0x092B34, 0xFFF6C9, 0xFFF1D7]),
        (
            16.8,
            [0x484D83, 0xE78B76, 0xFFDA7E, 0xC47F78, 0x975570, 0x44334C, 0xE28865, 0x211D39, 0xFFF4AD, 0xFFE7AB]
        ),
        (18, [0x39265E, 0xC05976, 0xFFB064, 0xBD6473, 0x783E69, 0x36234F, 0xBB6276, 0x180F32, 0xFFDE88, 0xFFC7A5]),
        (19, [0x191A4D, 0x5B539A, 0xF78C86, 0x765A9B, 0x503A78, 0x231D49, 0x6C5299, 0x100F2C, 0xFFF0CB, 0xE0A6C1]),
        (
            20.5,
            [0x0A1337, 0x243D79, 0xAE76AB, 0x54558E, 0x323A69, 0x142044, 0x334F7E, 0x0B1334, 0xFFF7D8, 0xA3A6DB]
        ),
        (24, [0x08132F, 0x1D346B, 0x846FAC, 0x494886, 0x2C3566, 0x101F42, 0x314882, 0x071329, 0xF9F4CE, 0x999ECC]),
    ].map { ($0.0, $0.1.map(Pigment.init)) }

    fileprivate var colors: [Pigment] {
        let time = hour
        let index = Self.stops.lastIndex(where: { $0.0 <= time }) ?? 0
        let a = Self.stops[index]
        let b = Self.stops[min(Self.stops.count - 1, index + 1)]
        let blend = (time - a.0) / max(0.01, b.0 - a.0)
        var p = zip(a.1, b.1).map { $0.mixed($1, blend) }
        let tints = [0x3B9A85, 0xF08352, 0x9270DB, 0x1A9FE0, 0xEE6E9F, 0xEBB443]
        if tint != 0, tints.indices.contains(tint) {
            for i in 0...7 {
                let weight = [0.12, 0.22, 0.16, 0.44, 0.43, 0.18, 0.4, 0.09][i]
                p[i] = p[i].mixed(Pigment(tints[tint]), weight * (1 - 0.65 * night))
            }
        }
        return p
    }
}

private struct RandomInk {
    var seed: UInt64
    mutating func value() -> Double {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(seed >> 32) / Double(UInt32.max)
    }
    mutating func between(_ lo: Double, _ hi: Double) -> Double { lo + value() * (hi - lo) }
}

/// A 402 × 874 illustration, drawn at the actual display scale. Most of the
/// painting changes once a minute. Only the small layer of ripples and birds moves.
struct Lake: View {
    let light: Light
    var moving = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dim
    @Environment(\.artworkScrollActivity) private var activity
    @State private var frozen: TimeInterval?
    @State private var pausedSeconds: TimeInterval = 0
    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let scaled = max(h, w * 2.11)
            painting.frame(width: max(w, h * 0.451), height: scaled)
                .position(x: w / 2, y: h / 2 + (scaled - h) * 0.073)
        }.clipped().ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            .onReceive(activity.scrolling.removeDuplicates()) { scrolling in
                guard moving || frozen != nil else { return }
                let time = Date().timeIntervalSinceReferenceDate
                if scrolling {
                    frozen = time
                } else if let start = frozen {
                    pausedSeconds += max(0, time - start)
                    frozen = nil
                }
            }
    }
    private var painting: some View {
        ZStack {
            Painting(light: light).equatable()
            TimelineView(
                .animation(
                    minimumInterval: 1 / 20, paused: !moving || frozen != nil || reduce || dim || phase != .active)
            ) { tick in
                let time =
                    moving && !reduce && !dim
                    ? (frozen ?? tick.date.timeIntervalSinceReferenceDate) - pausedSeconds : 0
                Canvas { context, size in
                    context.scaleBy(x: size.width / 402, y: size.height / 874)
                    Detail(light: light, time: time).draw(in: context)
                }
            }
        }
    }
}

private struct Painting: View, Equatable {
    let light: Light
    var body: some View {
        Canvas(opaque: true) { context, size in
            context.scaleBy(x: size.width / 402, y: size.height / 874)
            Landscape(light: light, c: context, p: light.colors).paint()
        }
    }
}

private struct Landscape {
    let light: Light
    let c: GraphicsContext
    let p: [Pigment]
    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
    private func shape(_ pairs: [Double]) -> Path {
        var path = Path()
        path.move(to: point(pairs[0], pairs[1]))
        for i in stride(from: 2, to: pairs.count, by: 2) { path.addLine(to: point(pairs[i], pairs[i + 1])) }
        path.closeSubpath()
        return path
    }
    private func flat(_ pairs: [Double], _ color: Color) { c.fill(shape(pairs), with: .color(color)) }
    private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
        c.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
    }
    private func circle(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
    }
    private func glow(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        let area = Path(CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        c.fill(
            area,
            with: .radialGradient(
                Gradient(colors: [color, color.opacity(0)]),
                center: point(x, y), startRadius: 0, endRadius: r))
    }
    private func wash(_ path: Path, _ y1: Double, _ y2: Double, _ colors: [Color]) {
        c.fill(
            path, with: .linearGradient(Gradient(colors: colors), startPoint: point(0, y1), endPoint: point(0, y2)))
    }

    func paint() {
        let n = light.night
        let sky = Path(CGRect(x: -1, y: -1, width: 405, height: 880))
        wash(sky, -10, 440, [p[0].color, p[0].mixed(p[1], 0.35).color, p[1].color, p[2].color])
        if n > 0.001 {
            var rng = RandomInk(seed: 125)
            for i in 0..<190 {
                let x = rng.between(0, 402)
                let y = rng.between(0, 370)
                let opacity = rng.between(0.25, 0.92) * n * min(1, (375 - y) / 115)
                let r = rng.between(0.25, 1.17)
                circle(x, y, r, .white.opacity(opacity))
                if i % 12 == 0 {
                    glow(x, y, 6, .white.opacity(0.32 * n))
                    flat(
                        [
                            x - 2.7, y, x - 0.6, y - 0.5, x, y - 4, x + 0.6, y - 0.5, x + 2.7, y, x + 0.6, y + 0.5,
                            x, y + 4, x - 0.6, y + 0.5,
                        ], .white.opacity(opacity))
                }
            }
        }
        if n > 0.001 {
            let orb = light.moonPosition
            let glowColor = p[8].color.opacity(n * n)
            glow(orb.x, orb.y, 145, glowColor.opacity(0.36))
            glow(orb.x, orb.y, 75, glowColor.opacity(0.48))
            let r = 25.0
            let copy = c
            copy.drawLayer { layer in
                layer.fill(
                    Path(ellipseIn: CGRect(x: orb.x - r, y: orb.y - r, width: r * 2, height: r * 2)),
                    with: .color(glowColor))
                layer.blendMode = .destinationOut
                layer.fill(
                    Path(
                        ellipseIn: CGRect(x: orb.x - r + 10, y: orb.y - r - 8, width: r * 2 - 2, height: r * 2 - 2)),
                    with: .color(.white))
            }
        }
        if n < 0.999 {
            let orb = light.sunPosition
            let glowColor = p[8].color.opacity(1 - n)
            glow(orb.x, orb.y, 145, glowColor.opacity(0.36))
            glow(orb.x, orb.y, 75, glowColor.opacity(0.48))
            let r = 30 + abs(light.hour - 12) * 1.7
            circle(orb.x, orb.y, r + 6, glowColor.opacity(0.16))
            circle(orb.x, orb.y, r, glowColor)
        }
        clouds()
        if light.coast {
            coastline()
        } else {
            peaks()
            water()
            forest()
        }
    }

    private func clouds() {
        var rng = RandomInk(seed: 13)
        for (x, y, w, h) in [
            (-28.0, 250.0, 137.0, 28.0), (60, 286, 125, 12), (258, 316, 190, 28),
            (342, 214, 107, 11), (-15, 294, 105, 17), (205, 337, 112, 9), (115, 239, 57, 6),
        ] {
            let base = p[2].mixed(p[9], 0.48).color
            let opacity = 0.72 - light.night * 0.56
            var cloud = Path()
            cloud.move(to: point(x, y))
            cloud.addCurve(
                to: point(x + w * 0.27, y - h * 0.48), control1: point(x + w * 0.08, y - h * 0.2),
                control2: point(x + w * 0.14, y - h * 0.65))
            cloud.addCurve(
                to: point(x + w * 0.56, y - h * 0.72), control1: point(x + w * 0.31, y - h * 1.2),
                control2: point(x + w * 0.5, y - h * 1.37))
            cloud.addCurve(
                to: point(x + w * 0.81, y - h * 0.31), control1: point(x + w * 0.66, y - h * 0.9),
                control2: point(x + w * 0.74, y - h * 0.52))
            cloud.addCurve(
                to: point(x + w, y), control1: point(x + w * 0.91, y - h * 0.34),
                control2: point(x + w * 0.98, y - h * 0.07))
            cloud.addQuadCurve(to: point(x, y), control: point(x + w * 0.35, y + h * 0.32))
            wash(cloud, y - h, y + 2, [base.opacity(opacity), base.opacity(opacity * 0.18)])
            for j in 0...3 {
                let a = x + rng.between(-0.18, 0.9) * w
                let b = y + Double(j) * 3.5 + rng.between(0, 3)
                flat(
                    [a, b, a + 0.2 * w, b - 1.6, a + rng.between(0.25, 0.65) * w, b, a + 0.1 * w, b + 1.3],
                    base.opacity(opacity * 0.5))
            }
        }
    }

    private func peaks() {
        let far = p[3].mixed(p[2], 0.41)
        let snow = p[9]
        // Distant ridge and its lit southern faces.
        wash(
            shape([
                -8, 360, 35, 334, 68, 349, 132, 319, 155, 325, 184, 304, 204, 328, 215, 323, 252, 356, 280, 342,
                300, 363, 328, 332, 342, 331, 393, 288, 410, 292, 410, 451, -8, 451,
            ]), 300, 430, [far.color, p[2].color])
        let lit = snow.mixed(far, 0.4).color
        flat([115, 359, 183, 304, 161, 333, 158, 329], lit)
        flat([184, 304, 205, 329, 194, 322, 187, 325, 185, 316, 174, 323], lit)
        flat([218, 332, 248, 354, 236, 351], lit)
        flat([317, 365, 395, 285, 374, 321, 364, 319, 361, 326], lit)

        let cliff = p[4].mixed(p[3], 0.35)
        wash(
            shape([
                -5, 303, 30, 323, 60, 312, 70, 318, 106, 282, 126, 312, 132, 311, 159, 345, 179, 354, 191, 370,
                227, 387, 260, 399, 276, 410, 349, 426, 365, 447, -5, 447,
            ]), 290, 436,
            [cliff.color, p[3].color, p[3].mixed(p[2], 0.67).color])
        let half = p[3].mixed(snow, 0.42).color
        flat([3, 337, 62, 311, 35, 344, 37, 334, 8, 349], half)
        flat(
            [
                106, 282, 126, 312, 132, 311, 160, 345, 147, 337, 151, 347, 117, 326, 111, 314, 103, 323, 93, 321,
                76, 338, 83, 318, 57, 333, 72, 316,
            ], snow.color)
        flat([106, 282, 92, 316, 97, 308, 83, 340, 95, 327, 104, 331, 92, 358, 50, 396, 16, 392, 60, 355], half)
        flat([106, 282, 102, 307, 97, 309, 96, 316, 81, 324, 94, 301], snow.color)
        flat(
            [106, 282, 114, 306, 120, 310, 116, 311, 124, 328, 109, 316, 106, 298, 100, 306],
            p[3].color.opacity(0.84))
        flat([132, 311, 140, 333, 133, 327, 138, 339, 126, 321], half)
        flat([126, 344, 165, 373, 161, 365, 208, 399, 163, 383], snow.color.opacity(0.48))
        flat([112, 321, 132, 346, 122, 342, 155, 380, 115, 364, 103, 350], cliff.color.opacity(0.58))
        flat([90, 323, 76, 362, 81, 355, 70, 379, 109, 337, 94, 345], p[3].color.opacity(0.86))
        flat(
            [0, 315, 30, 324, 40, 342, 50, 345, 68, 370, 100, 381, 135, 410, 15, 419, 0, 376],
            cliff.color.opacity(0.56))

        // A gap between the two ridges leaves the setting sun visible.
        wash(
            shape([
                191, 430, 230, 409, 252, 389, 268, 388, 292, 366, 306, 362, 340, 326, 348, 332, 379, 300, 389, 293,
                407, 287, 408, 444, 190, 444,
            ]), 306, 438, [cliff.color, p[3].color, far.color])
        flat([256, 403, 319, 350, 310, 376, 303, 374, 284, 393], half.opacity(0.55))
        flat(
            [
                327, 340, 340, 326, 348, 332, 388, 293, 404, 287, 404, 307, 392, 309, 374, 335, 379, 321, 351, 349,
                357, 338,
                343, 353, 339, 336,
            ], snow.color.opacity(0.8))
        flat([401, 294, 385, 330, 392, 325, 380, 346, 300, 390, 369, 334], p[3].color.opacity(0.75))
        flat([342, 342, 327, 374, 338, 365, 315, 396, 315, 375], half.opacity(0.7))
        let valley = p[4].mixed(p[2], 0.38)
        wash(
            shape([-8, 338, 44, 353, 89, 385, 114, 388, 149, 404, 221, 415, 262, 431, 310, 444, -8, 448]), 340, 444,
            [p[4].color, valley.color])
        wash(
            shape([132, 445, 185, 419, 251, 413, 275, 403, 305, 394, 346, 368, 366, 362, 404, 333, 409, 448]), 338,
            445,
            [p[4].color, p[4].mixed(p[3], 0.3).color])
        for j in 0...5 {
            let x = Double(j) * 100 - 90
            let y = 384 + 8.0 * Double(j)
            flat([x, y, x + 97, y - 3, x + 235, y + 1, x + 32, y + 2], p[2].color.opacity(0.17))
        }
    }

    private func water() {
        let lake = p[6]
        let deep = p[7]
        let water = Path(CGRect(x: -2, y: 433, width: 406, height: 450))
        wash(water, 433, 589, [lake.mixed(p[2], 0.49).color, lake.color, lake.mixed(deep, 0.57).color, deep.color])
        let orb = light.orb
        var rng = RandomInk(seed: 443)
        let shine = p[8].color
        glow(orb.x, 440, 68, shine.opacity(0.24 * (1 - light.night * 0.65)))
        for i in 0..<235 {
            let x = rng.between(-12, 410)
            let d = rng.value()
            let y = 434 + d * d * 151
            let w = rng.between(4, 40) * (0.6 + d)
            let color = i % 3 == 0 ? deep.color : p[2].color
            flat(
                [x, y, x + w * 0.52, y - 0.85 * d - 0.3, x + w, y, x + w * 0.4, y + d],
                color.opacity(rng.between(0.08, 0.34)))
        }
        for i in 0..<62 {
            let d = Double(i) / 62
            let y = 434 + 118 * d * d
            let x = orb.x + rng.between(-1, 1) * (10 + 50 * d)
            let w = rng.between(2, 22) * (1 - 0.25 * d)
            flat(
                [x - w, y, x, y - rng.between(0.35, 1.7), x + w, y, x, y + 0.55],
                shine.opacity((1 - 0.7 * d) * rng.between(0.32, 0.96) * (1 - 0.45 * light.night)))
        }
    }

    private func fir(
        _ x: Double, _ y: Double, _ height: Double, _ width: Double, _ color: Color, rng: inout RandomInk
    ) {
        var tree = Path()
        tree.move(to: point(x, y - height))
        let tiers = height < 21 ? 4 : 8
        for sign in [1.0, -1.0] {
            tree.move(to: point(x, y - height))
            for i in 1...tiers {
                let f = Double(i) / Double(tiers)
                let dy = y - height * (1 - f * 0.94)
                let dx = sign * (0.26 + f * 0.74) * width * rng.between(0.78, 1.1)
                tree.addLine(to: point(x + dx, dy))
                tree.addLine(to: point(x + dx * 0.65, dy - height * 0.018))
                tree.addLine(to: point(x + dx * 0.8, dy + height * 0.006))
                tree.addLine(to: point(x + dx * 0.33, dy - height * 0.031))
            }
            tree.addLine(to: point(x, y))
            tree.closeSubpath()
        }
        c.fill(tree, with: .color(color))
        if height > 20 { rect(x - width * 0.07, y - height * 0.21, width * 0.14, height * 0.24, color) }
    }

    private func forest() {
        var rng = RandomInk(seed: 929)
        let deep = p[7]
        let pine = p[5]
        let woods = p[5].mixed(p[4], 0.27)
        flat([-1, 376, 52, 399, 106, 404, 185, 428, 223, 433, 219, 437, -2, 443], woods.color)
        flat([404, 356, 359, 376, 331, 396, 308, 410, 256, 431, 250, 434, 405, 444], woods.color)
        for i in 0..<86 {
            let u = Double(i) / 86
            let left = 210 * u
            let right = 409 - 154 * u
            fir(left, 438 - 55 * pow(1 - u, 1.22), rng.between(4, 19) * (1.1 - u * 0.85), 3, woods.color, rng: &rng)
            fir(
                right, 435 - 71 * pow(1 - u, 1.45), rng.between(5, 19) * (1.1 - u * 0.75), 3, woods.color, rng: &rng
            )
        }
        flat([403, 390, 348, 418, 293, 436, 280, 442, 404, 452], pine.color)
        flat([403, 451, 280, 442, 324, 453, 311, 454, 403, 469], pine.color.opacity(0.58))
        for i in 0..<64 {
            let u = Double(i) / 63
            let h = rng.between(7, 33) * (1.1 - u * 0.88)
            fir(408 - 118 * u, 443 - 48 * pow(1 - u, 1.5), h, h * 0.24, pine.color, rng: &rng)
        }
        // Reflections are broken into short horizontal strokes.
        for _ in 0..<82 {
            let x = rng.between(-7, 179)
            let top = 469 - 7 * sin(x * 0.02)
            let h = rng.between(1, 67) * (1 - x / 190)
            flat([x - 5, top, x + 6, top, x + 2, top + h, x - 3, top + h * 0.89], pine.color.opacity(0.22))
        }
        flat([-2, 397, 43, 425, 118, 444, 154, 452, 184, 466, 151, 470, 84, 468, 36, 477, -2, 478], pine.color)
        for i in 0..<47 {
            let u = Double(i) / 46
            let h = rng.between(15, 48) * (1.1 - u * 0.73)
            fir(u * 167, 461 - 46 * pow(1 - u, 1.7), h, h * 0.21, pine.color, rng: &rng)
        }
        flat([-3, 425, 40, 433, 101, 447, 133, 451, 176, 466, 132, 474, 74, 474, 18, 481, -5, 480], deep.color)
        for (x, y, h) in [
            (8.0, 454.0, 98.0), (32, 467, 88), (48, 461, 59), (59, 459, 77), (79, 463, 47), (146, 463, 44),
            (160, 466, 27), (171, 467, 21),
        ] {
            fir(x, y, h, h * 0.19, deep.color, rng: &rng)
        }
        cabin()
        for _ in 0..<64 {
            let x = rng.between(-9, 145)
            let y = rng.between(475, 527)
            let w = rng.between(5, 32)
            flat([x, y, x + w * 0.35, y - 0.9, x + w, y, x + w * 0.7, y + 0.8], p[6].color.opacity(0.51))
        }
        // Close shore, framing the controls.
        for i in 0...25 {
            let u = Double(i) / 25
            let x = 410 - 120 * u
            let y = 531 + 32 * u
            let h = rng.between(20, 95) * (1 - u * 0.76)
            fir(x, y, h, h * 0.21, deep.color, rng: &rng)
        }
        flat([406, 505, 392, 511, 370, 516, 348, 533, 301, 546, 236, 571, 404, 625], deep.color)
        flat([-2, 507, 25, 514, 33, 521, 91, 534, 140, 560, 182, 565, -2, 649], deep.color)
        wash(
            Path(CGRect(x: 0, y: 512, width: 405, height: 375)), 516, 735,
            [deep.color.opacity(0), deep.color.opacity(0.96), deep.mixed(Pigment(0x030412), 0.45).color])
    }

    private func cabin() {
        let n = light.night
        let roof = Pigment(0xCA5640).mixed(p[5], 0.75 * n).color
        let gable = Pigment(0xF9BB73).mixed(p[5], 0.72 * n).color
        let wood = Pigment(0xB66242).mixed(p[7], 0.72 * n).color
        let shadow = p[7].color
        let window = Pigment(0xFFCE71).mixed(Pigment(0xFFEDA0), n).color
        rect(99, 425, 5, 14, wood)
        flat([80, 444, 116, 444, 130, 426, 144, 444, 144, 460, 80, 460], wood)
        flat([111, 444, 127, 427, 143, 444, 143, 460, 111, 460], gable)
        flat([75, 444, 90, 426, 128, 426, 110, 445], roof)
        flat([76, 443, 92, 424, 128, 424, 149, 445, 144, 445, 127, 428, 111, 446, 76, 446], shadow)
        flat([78, 442, 92, 425, 126, 425, 110, 443], roof)
        rect(80, 459, 67, 3, shadow)
        rect(125, 448, 6, 12, shadow)
        for x in [84.0, 95, 103, 114, 134] {
            rect(x, 448, 6.2, 7.7, shadow)
            rect(x + 1, 449, 4.2, 5.6, window)
            rect(x + 2.8, 449, 0.62, 5.8, wood)
            glow(x + 3, 452, 12, window.opacity(0.5 * n))
        }
        circle(127, 439, 3.0, shadow)
        circle(127, 439, 2.3, window)
        glow(126, 440, 20, window.opacity(0.42 * n))
        for i in 0..<5 {
            let y = 472.0 + Double(i) * 4.0
            let x = 121.0 + 3.4 * cos(y)
            rect(x, y, 9, 1.5, window.opacity(0.53 * n))
            rect(x - 24, y + 1, 7, 1, window.opacity(0.3 * n))
        }
        rect(148, 463, 47, 2, shadow)
        for x in [166.0, 182, 193] { rect(x, 459, 1.9, 11, shadow) }
    }
}

private struct Detail {
    let light: Light
    let time: Double
    func draw(in c: GraphicsContext) {
        let night = light.night
        if light.coast { sweep(c) }
        let ink = Color(rgb: 0x0B2737)
        var rng = RandomInk(seed: 551)
        for i in 0..<34 {
            let y = 443 + rng.between(0, 77)
            let phase = time * rng.between(0.55, 1.4) + Double(i) * 1.61
            let x = light.orb.x + rng.between(-44, 44) + 2.5 * cos(phase)
            let w = (1.05 + sin(phase)) * 5
            c.fill(
                Path(roundedRect: CGRect(x: x - w / 2, y: y, width: w, height: 1.1), cornerRadius: 0.55),
                with: .color(.white.opacity(0.46 + 0.35 * sin(phase))))
        }
        if night < 1 {
            for (dx, dy, s) in [(0.0, 3.0, 7.0), (24, -12, 5.2), (42, 6, 4.3), (13, 16, 3.6)] {
                let x = 144 + dx + sin(time / 18) * 18
                let y = 264 + dy + sin(time / 2 + dx) * 1.2
                let lobes = s * (0.36 + 0.24 * sin(time * 2.1 + dy))
                var bird = Path()
                bird.move(to: CGPoint(x: x - s, y: y - lobes))
                bird.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 1, y: y - s * 0.53))
                bird.addQuadCurve(
                    to: CGPoint(x: x + s, y: y - lobes - 1), control: CGPoint(x: x + 2, y: y - s * 0.7))
                c.stroke(
                    bird, with: .color(ink.opacity((1 - night) * 0.8)),
                    style: StrokeStyle(lineWidth: s * 0.2, lineCap: .round))
            }
        }
        let x = (light.coast ? 299 : 241) + sin(time / 20) * 17
        let y = (light.coast ? 457 : 466) + sin(time / 2.7) * 0.95
        var boat = c
        boat.translateBy(x: x, y: y)
        boat.rotate(by: .degrees(sin(time / 3) * 2))
        func area(_ a: [CGPoint], _ color: Color) {
            var path = Path()
            path.addLines(a)
            path.closeSubpath()
            boat.fill(path, with: .color(color))
        }
        let cloth = Color(rgb: 0xFFF6DB).opacity(0.98 - night * 0.38)
        area([CGPoint(x: -13, y: 0), CGPoint(x: 15, y: 0), CGPoint(x: 9, y: 4), CGPoint(x: -9, y: 4)], ink)
        area([CGPoint(x: 0, y: -31), CGPoint(x: -12, y: -3), CGPoint(x: 0, y: -3)], cloth)
        area([CGPoint(x: 2, y: -25), CGPoint(x: 11, y: -3), CGPoint(x: 2, y: -3)], cloth.opacity(0.84))
        area([CGPoint(x: 1, y: -33), CGPoint(x: 1, y: -29), CGPoint(x: -6, y: -31)], .apricot)
        area([CGPoint(x: -10, y: 7), CGPoint(x: 8, y: 7), CGPoint(x: 1, y: 22)], cloth.opacity(0.23))
        for k in 0...3 {
            let a = Double(k)
            boat.fill(
                Path(CGRect(x: -14 + sin(time + a) * 3, y: 6 + a * 3, width: 20 - 2 * a, height: 0.85)),
                with: .color(.white.opacity(0.53 - a * 0.1)))
        }
    }
}

extension Landscape {
    fileprivate func coastline() {
        let n = light.night
        let mist = p[2]
        let sea = p[6]
        let rock = p[5]
        let ink = p[7]
        let foam = p[9].mixed(Pigment(0xE5FFFF), 0.2).color
        let sand = Pigment(0xEDC38E).mixed(p[2], 0.24).mixed(rock, n * 0.79)
        let grass = Pigment(0x72A273).mixed(p[4], 0.45).mixed(rock, n * 0.85)
        let sun = light.orb
        glow(sun.x, 412, 126, mist.color.opacity(0.4))
        // A thin island chain beyond the cape.
        wash(
            shape([
                196, 434, 239, 427, 254, 421, 273, 418, 305, 404, 322, 407, 343, 396, 368, 395, 394, 381, 407, 382,
                407, 445, 196, 445,
            ]),
            386, 435, [p[3].mixed(mist, 0.25).color, p[3].mixed(mist, 0.72).color])
        flat([298, 434, 337, 421, 346, 411, 374, 411, 403, 397, 408, 438], p[4].mixed(mist, 0.4).color)
        flat([-10, 367, 76, 378, 121, 398, 149, 403, 163, 418, 234, 431, 238, 437, -5, 438], p[3].color)
        water()
        rect(0, 433, 405, 1.45, foam.opacity(0.57))
        // Pale shoals and two curling waves.
        flat(
            [134, 478, 226, 484, 407, 457, 409, 482, 283, 490, 207, 502, 135, 494],
            sea.mixed(mist, 0.32).color.opacity(0.63))
        var surf = Path()
        surf.move(to: point(414, 471))
        surf.addCurve(to: point(166, 511), control1: point(339, 507), control2: point(224, 488))
        surf.addQuadCurve(to: point(276, 555), control: point(122, 531))
        surf.addLine(to: point(430, 575))
        surf.closeSubpath()
        wash(surf, 473, 562, [sea.color.opacity(0.3), sea.mixed(p[9], 0.37).color, rock.color])
        var beach = Path()
        beach.move(to: point(416, 506))
        beach.addCurve(to: point(217, 542), control1: point(364, 522), control2: point(273, 512))
        beach.addQuadCurve(to: point(110, 565), control: point(182, 560))
        beach.addLine(to: point(410, 615))
        beach.closeSubpath()
        wash(beach, 505, 590, [sand.color, ink.color])
        c.stroke(beach, with: .color(foam.opacity(0.84)), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        var rng = RandomInk(seed: 286)
        for i in 0...3 {
            let y = 471 + Double(i) * 15
            var line = Path()
            line.move(to: point(409, y - 21))
            line.addCurve(to: point(201, y + 20), control1: point(365, y + 8), control2: point(257, y - 10))
            c.stroke(line, with: .color(foam.opacity(0.63 - Double(i) * 0.09)), lineWidth: 0.9 + Double(i) * 0.48)
        }
        for i in 0..<65 {
            let t = Double(i) / 65
            let x = 205 + t * 207
            let y = 493 - 35 * t + sin(t * 5.8) * 4 + rng.between(-1, 1)
            flat([x, y, x + rng.between(2, 10), y - 3, x + 14, y - 2], foam.opacity(rng.between(0.24, 0.76)))
        }
        // Shadowed cliff faces and salt grass.
        flat(
            [
                -1, 395, 52, 391, 86, 398, 130, 406, 149, 416, 162, 416, 179, 427, 174, 441, 185, 448, 187, 457,
                214, 469, 211, 474, 153, 481,
                76, 484, 39, 499, -1, 498,
            ], ink.color)
        flat([95, 411, 145, 413, 160, 434, 142, 450, 154, 469, 117, 467, 100, 477, 80, 471], rock.color)
        flat([176, 426, 168, 455, 174, 458, 160, 473, 205, 472, 189, 459, 180, 442], p[4].mixed(ink, 0.42).color)
        flat([153, 444, 138, 424, 145, 466, 154, 474], ink.color)
        flat([200, 462, 179, 454, 178, 467, 162, 474, 211, 470], p[3].color.opacity(0.46))
        flat([39, 405, 90, 419, 69, 429, 55, 447, 42, 450, 16, 479, -1, 481, -1, 414], rock.color)
        wash(
            shape([
                -2, 389, 45, 384, 87, 400, 126, 404, 154, 415, 175, 423, 166, 433, 124, 431, 94, 419, 82, 418, 65,
                427, 0, 431,
            ]),
            384, 434, [grass.mixed(mist, 0.25).color, grass.color, rock.color])
        flat([-1, 397, 49, 394, 62, 398, 24, 402, 11, 414, -5, 414], grass.mixed(mist, 0.36).color)
        flat([72, 409, 106, 408, 153, 416, 136, 419, 106, 414], sand.color.opacity(0.8))
        beacon()
        for (x, y, w) in [
            (170.0, 482.0, 17.0), (217, 485, 11), (129, 493, 10), (292, 507, 13), (315, 503, 6), (178, 509, 7),
        ] {
            flat([x - w, y, x - w * 0.4, y - w * 0.58, x + w * 0.42, y - w * 0.37, x + w, y], rock.color)
            flat([x - w, y + 1, x + w * 1.4, y, x + w * 0.37, y + 2], foam.opacity(0.7))
        }
        // Sea oats and wildflowers on the near headland.
        flat(
            [-3, 464, 32, 484, 61, 486, 92, 510, 117, 513, 152, 538, 211, 563, 413, 571, 413, 880, -4, 880],
            ink.color)
        for i in 0..<107 {
            let x = rng.between(-9, 130)
            let y = 471 + x * 0.51 + rng.between(-7, 9)
            let r = rng.between(4, 12)
            circle(x, y, r, grass.mixed(ink, rng.between(0.42, 0.98)).color)
            if i % 3 == 0 {
                let len = rng.between(11, 25)
                flat([x - 0.7, y, x + 3, y - len, x + 1.7, y], grass.color)
                circle(x + 3, y - len, 1.4, foam.opacity(0.74))
            }
        }
        wash(
            Path(CGRect(x: 0, y: 514, width: 406, height: 365)), 515, 675,
            [ink.color.opacity(0), ink.color, ink.mixed(Pigment(0x030412), 0.42).color])
    }

    fileprivate func beacon() {
        let night = light.night
        let white = Pigment(0xFFF5D9).mixed(p[3], 0.71 * night)
        let stripe = Pigment(0xD34F36).mixed(p[5], 0.67 * night)
        let iron = p[7].mixed(Pigment(0x1E2333), 0.35)
        let beam = Pigment(0xFFF1AD)
        let side = white.mixed(p[5], 0.61).color
        // Keeper’s house.
        flat([19, 378, 35, 365, 76, 365, 89, 378, 89, 402, 19, 396], side)
        flat([52, 378, 69, 361, 86, 377, 86, 402, 52, 400], white.color)
        flat([15, 378, 28, 360, 70, 360, 51, 378], stripe.color)
        flat([13, 380, 16, 377, 50, 377, 69, 359, 89, 378, 85, 379, 69, 363, 52, 381], iron.color)
        rect(30, 354, 6, 10, stripe.color)
        rect(29, 353, 8, 2, iron.color)
        for x in [25.0, 37, 57, 73] {
            rect(x, 384, 6, 8, iron.color)
            rect(x + 1, 385, 4, 6, beam.color.opacity(0.55 + night * 0.45))
            glow(x + 3, 388, 10, beam.color.opacity(night * 0.37))
        }
        // Tapered shaft and a narrow reflected edge.
        flat([95, 315, 121, 315, 135, 410, 81, 410], white.color)
        flat([92, 336, 124, 336, 126.8, 355, 89, 355], stripe.color)
        flat([86, 375, 129.5, 375, 132.5, 393, 83.7, 393], stripe.color)
        flat([95, 315, 105, 315, 100, 410, 81, 410], iron.color.opacity(0.41))
        flat([116, 315, 120, 315, 134, 409, 128, 409], white.color.opacity(0.42))
        flat([81, 407, 135, 407, 139, 412, 77, 412], iron.color)
        for y in [325.0, 344, 365, 384] { rect(108, y, 3.1, 6.5, iron.color) }
        rect(104, 395, 9, 13, iron.color)
        // Lantern railing and copper roof.
        flat([87, 309, 129, 309, 121, 319, 95, 319], iron.color)
        rect(86, 308, 44, 3.1, iron.color)
        rect(87, 301, 42, 1, iron.color)
        for x in stride(from: 88.0, through: 128.0, by: 5) { rect(x, 301, 0.9, 8, iron.color) }
        rect(96, 288, 24, 20, iron.color)
        rect(98, 289, 20, 15, beam.color)
        rect(104, 289, 1, 16, iron.color)
        rect(111, 289, 1, 16, iron.color)
        flat([91, 288, 93, 284, 108, 274, 123, 284, 125, 288], stripe.color)
        flat([91, 288, 94, 284, 108, 274, 101, 286, 125, 286, 125, 289, 91, 289], iron.color.opacity(0.75))
        rect(107.2, 266, 1.6, 11, iron.color)
        circle(108, 266, 2.3, stripe.color)
        glow(108, 297, 35, beam.color.opacity(0.33 + night * 0.38))
        glow(108, 297, 12, .white.opacity(0.45 + night * 0.45))
    }
}

extension Detail {
    fileprivate func sweep(_ c: GraphicsContext) {
        let night = min(1, light.night * 1.4)
        if night > 0.01 {
            let start = CGPoint(x: 108, y: 297)
            let angle = sin(time * 0.32) * 0.19 + 0.071
            let end = CGPoint(x: 435, y: 297 + tan(angle) * 327)
            var path = Path()
            path.addLines([
                CGPoint(x: 108, y: 293), CGPoint(x: 436, y: end.y - 30), CGPoint(x: 436, y: end.y + 30),
                CGPoint(x: 108, y: 302),
            ])
            path.closeSubpath()
            let color = Color(rgb: 0xFFEBA6)
            c.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.48 * night), color.opacity(0.12 * night), color.opacity(0)]),
                    startPoint: start, endPoint: end))
        }
        for i in 0...3 {
            let v = Double(i)
            let x = 198 + cos(v + time / 3) * 7
            let y = 501 + v * 9 + sin(time * 0.8 + v) * 2.1
            var wave = Path()
            wave.move(to: CGPoint(x: x, y: y))
            wave.addCurve(
                to: CGPoint(x: 420, y: y - 31), control1: CGPoint(x: 256, y: y - 23),
                control2: CGPoint(x: 350, y: y - 6))
            c.stroke(wave, with: .color(.white.opacity(0.19 + 0.12 * cos(time * 0.8 + v))), lineWidth: 1.6)
        }
    }
}

/// A miniature day using the same color stops and daylight window as the sky.
struct DaylightScrubber: View {
    @Binding var minute: Double
    let scene: Light
    let playing: Bool
    @AppStorage("haptics") private var haptics = true
    var stripe: LinearGradient {
        let pigments = stride(from: 0, through: 1440, by: 30).map { m -> Color in
            let sample = Light(
                minute: m, sunrise: scene.sunrise, sunset: scene.sunset, tint: scene.tint, coast: scene.coast)
            let p = sample.colors
            return p[1].mixed(p[2], sample.night > 0.5 ? 0.05 : 0.22).color
        }
        return LinearGradient(colors: pigments, startPoint: .leading, endPoint: .trailing)
    }
    var body: some View {
        GeometryReader { proxy in
            let span = max(1, proxy.size.width - 36)
            ZStack(alignment: .leading) {
                Capsule().fill(stripe).frame(height: 17)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.8))
                ForEach([scene.sunrise, 720, scene.sunset], id: \.self) { mark in
                    Circle().fill(.white.opacity(0.9)).frame(width: 4, height: 4)
                        .offset(x: 16 + span * Double(mark) / 1439)
                }
                Circle().fill(Color.pearl).frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: scene.symbol).font(.body.weight(.semibold)).foregroundStyle(Color.lakeInk)
                    )
                    .shadow(color: .black.opacity(0.32), radius: 5, y: 2)
                    .offset(x: span * minute / 1439)
            }.frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { event in
                        minute = max(0, min(1439, ((event.location.x - 18) / span * 1439).rounded()))
                    })
        }.frame(height: 44)
            .sensoryFeedback(.selection, trigger: scene.name) { _, _ in haptics && !playing }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview time").accessibilityValue(Int(minute).asClock)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: minute = min(1439, minute + 15)
                case .decrement: minute = max(0, minute - 15)
                @unknown default: break
                }
            }
    }
}
