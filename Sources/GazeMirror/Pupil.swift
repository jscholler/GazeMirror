import CoreGraphics
import CoreVideo

// Adapts GazeTracking’s dark-region threshold and centroid method. See THIRD-PARTY-NOTICES.
struct LumaImage {
    let data: UnsafePointer<UInt8>
    let width: Int
    let height: Int
    let stride: Int

    init?(_ buffer: CVPixelBuffer) {
        guard let address = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        data = UnsafeRawPointer(address).assumingMemoryBound(to: UInt8.self)
        width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
    }

    func pupil(near seed: CGPoint, outline: [CGPoint], eyeWidth: CGFloat) -> CGPoint? {
        guard eyeWidth >= 12, !outline.isEmpty else { return nil }
        let eye = CGMutablePath()
        eye.addLines(between: outline)
        eye.closeSubpath()
        let bounds = eye.boundingBoxOfPath.insetBy(dx: 1, dy: 0)
        let search = bounds.intersection(CGRect(
            x: seed.x - eyeWidth * 0.30, y: bounds.minY,
            width: eyeWidth * 0.60, height: bounds.height
        ))
        guard !search.isNull, search.width > 2, search.height > 2 else { return nil }
        let left = max(1, Int(search.minX.rounded(.up)))
        let right = min(width - 2, Int(search.maxX.rounded(.down)))
        let top = max(1, Int(search.minY.rounded(.up)))
        let bottom = min(height - 2, Int(search.maxY.rounded(.down)))
        guard left <= right, top <= bottom else { return nil }

        var pixels: [(point: CGPoint, value: Int)] = []
        for y in top...bottom {
            for x in left...right {
                let point = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
                guard eye.contains(point) else { continue }
                let index = y * stride + x
                let value = (Int(data[index]) * 4 + Int(data[index - 1]) + Int(data[index + 1])
                    + Int(data[index - stride]) + Int(data[index + stride])) / 8
                pixels.append((point, value))
            }
        }
        guard pixels.count >= 12 else { return nil }
        let levels = pixels.map(\.value).sorted()
        let threshold = levels[levels.count / 4]
        guard levels[levels.count * 3 / 4] - threshold >= 8 else { return nil }

        var center = CGPoint.zero
        var total = 0.0
        for pixel in pixels where pixel.value <= threshold {
            let distance = hypot(pixel.point.x - seed.x, pixel.point.y - seed.y) / eyeWidth
            let weight = Double(threshold - pixel.value + 3) * exp(-18 * distance * distance)
            center.x += pixel.point.x * weight
            center.y += pixel.point.y * weight
            total += weight
        }
        guard total > 0 else { return nil }
        return CGPoint(x: center.x / total, y: center.y / total)
    }
}
