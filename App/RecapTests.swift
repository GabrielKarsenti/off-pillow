#if DEBUG && targetEnvironment(simulator)
import UIKit

extension TestScene {
    @MainActor static func checkRecap() async throws {
        guard enabled else { return }
        func check(_ ok: Bool, _ text: String) throws {
            if !ok { throw NSError(domain: "SyntheticFrame", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
        }
        let space = "TestRecap-" + UUID().uuidString
        let defaults = Routine.prefs
        let old = defaults.string(forKey: MirrorChoice.key)
        defer { defaults.set(old, forKey: MirrorChoice.key) }
        let archive = MirrorArchive(namespace: space)
        let size = CGSize(width: 600, height: 900)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let mock = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setFill()
            context.fill(CGRect(x: 190, y: 420, width: 100, height: 30))
        }
        for box in [CGRect(x: 0.08, y: 0.4, width: 0.2, height: 0.15),
                    CGRect(x: 0.45, y: 0.15, width: 0.35, height: 0.38)] {
            let placement = MirrorFraming.placement(source: size, face: box)
            let point = CGPoint(x: placement.minX + box.midX * placement.width,
                                y: placement.minY + (1 - box.midY) * placement.height)
            try check(abs(point.x - 400) < 1 && abs(point.y - 390) < 1, "Face centering failed")
            try check(abs(box.height * placement.height - 320) < 1, "Face scale mismatch")
        }
        let fallback = MirrorFraming.placement(source: size, face: nil)
        try check(fallback.width <= 800 && fallback.height <= 1000, "Fallback cropped the photo")
        defaults.set("discard", forKey: MirrorChoice.key)
        do {
            try await archive.keep(mock, at: .now)
            try check(false, "Declined frame accepted")
        } catch MirrorArchive.Issue.unavailable {}
        let declined = try await archive.frames()
        try check(declined.isEmpty, "Declined photo persisted")
        defaults.set("keep", forKey: MirrorChoice.key)
        let aligned = try await archive.keep(mock, at: .now)
        try check(!aligned, "No-face fallback expected")
        try await archive.keep(mock, at: .now.addingTimeInterval(60))
        let reopened = MirrorArchive(namespace: space)
        let frames = try await reopened.frames()
        try check(frames.count == 2 && frames[0].date < frames[1].date, "Frame order")
        let folder = reopened.folder
        let file = folder.appendingPathComponent(frames[0].id + ".frame")
        for url in [folder, file] {
            let attrs = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
            try check(attrs.isExcludedFromBackup == true, "Backup exclusion missing")
        }
        let raw = try Data(contentsOf: file)
        try check(UIImage(data: raw) == nil, "Readable frame on disk")
        let decoded = try await reopened.image(frames[0])
        try check(decoded.size == MirrorFraming.size, "Wrong playback dimensions")
        var changed = raw
        changed[0] ^= 1
        try changed.write(to: file)
        var rejected = false
        do { _ = try await reopened.image(frames[0]) } catch { rejected = true }
        try check(rejected, "Damaged frame accepted")
        try await reopened.remove(frames[0])
        let left = try await archive.frames()
        try check(left.count == 1, "Delete one")
        try await reopened.erase()
        let empty = try await archive.frames()
        try check(empty.isEmpty && !FileManager.default.fileExists(atPath: folder.path), "Delete all")
        // Two synthetic frames for the UI test in a dedicated simulator suite.
        if env["BRUSH_TEST_DATA"] == "recapTest" {
            try await MirrorArchive.shared.keep(mock, at: .now.addingTimeInterval(-86400))
            try await MirrorArchive.shared.keep(mock, at: .now)
        }
    }
}
#endif
