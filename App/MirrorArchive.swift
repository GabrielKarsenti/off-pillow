import CryptoKit
import Security
import UIKit
import Vision

enum MirrorChoice {
    static let key = "mirrorRecapChoice"
    static var keepsPhotos: Bool { Routine.prefs.string(forKey: key) == "keep" }
}

/// Only a re-rendered, metadata-free frame is encrypted. No face templates,
/// original camera files or intermediate frames are written to disk.
enum MirrorFraming {
    static let size = CGSize(width: 800, height: 1000)

    // Vision boxes use normalized bottom-left coordinates. The rendered face
    // center is 39% down the frame, with headroom around its upper edge.
    static func placement(source: CGSize, face: CGRect?) -> CGRect {
        let scaleToFit = min(size.width / source.width, size.height / source.height)
        guard let face, face.width > 0.05, face.height > 0.045,
              CGRect(x: 0, y: 0, width: 1, height: 1).contains(face) else {
            let width = source.width * scaleToFit, height = source.height * scaleToFit
            return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
        }
        let scale = min(4 * scaleToFit, max(0.65 * scaleToFit, size.height * 0.32 / (face.height * source.height)))
        let w = source.width * scale, h = source.height * scale
        return CGRect(x: size.width * 0.5 - face.midX * w, y: size.height * 0.39 - (1 - face.midY) * h,
                      width: w, height: h)
    }
    static func render(_ image: UIImage) throws -> (Data, Bool) {
        guard image.size.width > 0, image.size.height > 0 else { throw MirrorArchive.Issue.unavailable }
        let scale = min(1, 2200 / max(image.size.width, image.size.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        var face: CGRect?
        if let cg = upright.cgImage {
            let detector = VNDetectFaceRectanglesRequest()
            do {
                try VNImageRequestHandler(cgImage: cg, orientation: .up).perform([detector])
                let sorted = (detector.results ?? []).filter {
                    $0.confidence >= 0.7 && $0.boundingBox.width > 0.05 && $0.boundingBox.height > 0.045
                }.sorted { $0.boundingBox.height > $1.boundingBox.height }
                if let best = sorted.first, sorted.count == 1 || best.boundingBox.height > sorted[1].boundingBox.height * 1.4 {
                    face = best.boundingBox.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                }
            } catch { face = nil }
        }
        let frame = UIGraphicsImageRenderer(size: Self.size, format: format).image { context in
            UIColor(red: 0.035, green: 0.095, blue: 0.12, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: Self.size))
            upright.draw(in: placement(source: size, face: face))
        }
        guard let bytes = frame.jpegData(compressionQuality: 0.89) else { throw MirrorArchive.Issue.unavailable }
        return (bytes, face != nil)
    }
}

actor MirrorArchive {
    #if DEBUG && targetEnvironment(simulator)
    static let shared = MirrorArchive(namespace: TestScene.enabled
        ? "TestRecap-" + (TestScene.env["BRUSH_TEST_SUITE"] ?? UUID().uuidString) : "MirrorRecap")
    #else
    static let shared = MirrorArchive()
    #endif
    enum Issue: Error { case unavailable }
    struct Frame: Identifiable, Hashable {
        let id: String
        var date: Date { Date(timeIntervalSince1970: (Double(id.split(separator: "_").first ?? "") ?? 0) / 1000) }
    }
    let folder: URL
    private let service: String
    private let fm = FileManager.default
    init(namespace: String = "MirrorRecap") {
        folder = URL.applicationSupportDirectory.appendingPathComponent(namespace, isDirectory: true)
        service = (Bundle.main.bundleIdentifier ?? "OffPillow") + "." + namespace
    }
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "local-mirror-v1", kSecAttrSynchronizable as String: false]
    }
    private func key(create: Bool) throws -> SymmetricKey {
        var request = query
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecSuccess, let bytes = value as? Data { return SymmetricKey(data: bytes) }
        guard create, status == errSecItemNotFound else { throw Issue.unavailable }
        let key = SymmetricKey(size: .bits256)
        var insert = query
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        insert[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw Issue.unavailable }
        return key
    }
    private func protect(_ url: URL) throws {
        try fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        var resource = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try resource.setResourceValues(values)
        let check = try URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
        guard check.isExcludedFromBackup == true else { throw Issue.unavailable }
        #if !targetEnvironment(simulator)
        let attributes = try fm.attributesOfItem(atPath: url.path)
        guard attributes[.protectionKey] as? FileProtectionType == .complete else { throw Issue.unavailable }
        #endif
    }
    @discardableResult func keep(_ image: UIImage, at date: Date) throws -> Bool {
        guard MirrorChoice.keepsPhotos else { throw Issue.unavailable }
        let (bytes, aligned) = try MirrorFraming.render(image)
        guard MirrorChoice.keepsPhotos else { throw Issue.unavailable }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true,
                               attributes: [.protectionKey: FileProtectionType.complete])
        try protect(folder)
        let id = "\(Int64(date.timeIntervalSince1970 * 1000))_\(UUID().uuidString)"
        let file = folder.appendingPathComponent(id).appendingPathExtension("frame")
        let box = try AES.GCM.seal(bytes, using: key(create: true), authenticating: Data(id.utf8))
        guard let encrypted = box.combined, MirrorChoice.keepsPhotos else { throw Issue.unavailable }
        do {
            try encrypted.write(to: file, options: [.atomic, .completeFileProtection])
            try protect(file)
            guard MirrorChoice.keepsPhotos else { throw Issue.unavailable }
        } catch {
            try? fm.removeItem(at: file)
            throw Issue.unavailable
        }
        return aligned
    }
    func frames() throws -> [Frame] {
        guard fm.fileExists(atPath: folder.path) else { return [] }
        return try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "frame" }
            .map { Frame(id: $0.deletingPathExtension().lastPathComponent) }
            .sorted { $0.date < $1.date }
    }
    private func url(_ frame: Frame) throws -> URL {
        guard !frame.id.contains("/"), !frame.id.contains("..") else { throw Issue.unavailable }
        return folder.appendingPathComponent(frame.id).appendingPathExtension("frame")
    }
    func image(_ frame: Frame) throws -> UIImage {
        let bytes = try Data(contentsOf: url(frame))
        let content = try AES.GCM.open(.init(combined: bytes), using: key(create: false),
                                       authenticating: Data(frame.id.utf8))
        guard let image = UIImage(data: content) else { throw Issue.unavailable }
        return image
    }
    func remove(_ frame: Frame) throws { try fm.removeItem(at: url(frame)) }
    func erase() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Issue.unavailable }
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
    }
}
