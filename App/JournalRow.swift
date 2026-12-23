import Vision
import ImageIO

enum JournalRow {
    static func accepts(_ data: Data, day: Date) throws -> Bool {
        guard data.count <= 24*1024*1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 2800,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary), image.width >= 350, image.height > image.width else { return false }
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        let labels = (request.results ?? []).compactMap { item -> (String, CGRect)? in
            guard let found = item.topCandidates(1).first else { return nil }
            return (found.string.uppercased().filter(\.isLetter), item.boundingBox)
        }
        let names = ["SUN","MON","TUE","WED","THU","FRI","SAT"]
        guard let header = labels.first(where: { $0.0 == "MYJOURNAL" }) else { return false }
        let aspect = CGFloat(image.height) / CGFloat(image.width)
        let row = labels.filter {
            names.contains($0.0) && (0.05...0.22).contains((header.1.midY - $0.1.midY) * aspect)
        }.sorted { $0.1.midX < $1.1.midX }
        guard row.count == 7, let start = names.firstIndex(of: row[0].0) else { return false }
        for i in 0..<7 {
            guard row[i].0 == names[(start+i)%7],
                  abs(row[i].1.midY-row[0].1.midY)*aspect < 0.02,
                  i == 0 || (0.075...0.155).contains(row[i].1.midX-row[i-1].1.midX) else { return false }
        }
        guard Habit.matchesJournalRow(day, previous: row[5].0, today: row[6].0, checked: true) else { return false }
        // Normalize to screen width and sample only the area below yesterday's label.
        let w = 1200, h = Int(aspect * CGFloat(w))
        let x = Int(row[5].1.midX * CGFloat(w)), y = Int((1-row[5].1.midY)*CGFloat(h))
        guard x > 55, x < w-55, y+145 < h,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let buffer = ctx.data else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = buffer.assumingMemoryBound(to: UInt8.self)
        var sx = 0, sy = 0, count = 0
        for j in (y+22)...(y+140) {
            for i in (x-50)...(x+50) {
                let k = (j*w+i)*4
                if p[k+1] > 145 && Int(p[k+1])-Int(p[k]) > 52 && p[k+1] > p[k+2] {
                    sx += i
                    sy += j
                    count += 1
                }
            }
        }
        guard (1250...5700).contains(count) else { return false }
        let cx = sx/count, cy = sy/count, radius = sqrt(Double(count)/2.8)
        guard cy+45 < h else { return false }
        func dark(_ dx: Double, _ dy: Double) -> Bool {
            let a = cx + Int(dx*radius), b = cy + Int(dy*radius)
            for j in (b-3)...(b+3) {
                for i in (a-3)...(a+3) where p[(j*w+i)*4+1] < 95 { return true }
            }
            return false
        }
        return dark(-0.45, 0) && dark(-0.17, 0.30) && dark(0.15, 0) &&
            dark(0.44,-0.30) && !dark(-0.35,-0.46) && !dark(0.40,0.42)
    }
}
