import Foundation

struct Display: Equatable {
    let id: UInt32
    let name: String
    let frame: CGRect

    func point(x: Double, yFromTop: Double) -> CGPoint {
        CGPoint(x: frame.minX + x * frame.width, y: frame.maxY - yFromTop * frame.height)
    }
}

struct Desktop {
    let displays: [Display]

    var bounds: CGRect { displays.reduce(.null) { $0.union($1.frame) } }

    var signature: [String] {
        displays.map {
            "\($0.id):\($0.frame.minX):\($0.frame.minY):\($0.frame.width):\($0.frame.height)"
        }.sorted()
    }

    func hit(_ point: CGPoint) -> GazeHit? {
        guard let display = displays.first(where: { $0.frame.contains(point) }) else { return nil }
        return GazeHit(display: display, point: point)
    }

    func mapRect(for frame: CGRect, in size: CGSize) -> CGRect {
        let desktop = bounds
        guard desktop.width > 0, desktop.height > 0, !desktop.isNull else { return .zero }
        let scale = min(size.width / desktop.width, size.height / desktop.height)
        return CGRect(
            x: (size.width - desktop.width * scale) / 2 + (frame.minX - desktop.minX) * scale,
            y: (size.height - desktop.height * scale) / 2 + (desktop.maxY - frame.maxY) * scale,
            width: frame.width * scale,
            height: frame.height * scale
        )
    }
}

struct GazeHit {
    let display: Display
    let point: CGPoint

    var x: Double { (point.x - display.frame.minX) / display.frame.width }
    var y: Double { (display.frame.maxY - point.y) / display.frame.height }

    var region: String {
        let column = min(2, max(0, Int(x * 3)))
        let row = min(2, max(0, Int(y * 3)))
        return [
            ["Upper left", "Top center", "Upper right"],
            ["Middle left", "Center", "Middle right"],
            ["Lower left", "Bottom center", "Lower right"]
        ][row][column]
    }
}

struct CalibrationSample {
    let features: [Double]
    let point: CGPoint
    let display: Display
}

struct GazeModel: Codable {
    private let mean: [Double]
    private let scale: [Double]
    private let rows: [[Double]]
    private let xWeights: [Double]
    private let yWeights: [Double]

    static func fit(_ samples: [CalibrationSample], in bounds: CGRect) -> GazeModel? {
        guard let count = samples.first?.features.count, count > 0,
              samples.count >= count, bounds.width > 0, bounds.height > 0 else { return nil }
        let mean = (0..<count).map { column in
            samples.reduce(0.0) { $0 + $1.features[column] } / Double(samples.count)
        }
        let variance = (0..<count).map { column in
            samples.reduce(0.0) { $0 + pow($1.features[column] - mean[column], 2) } / Double(samples.count)
        }
        let scale = variance.map { max(sqrt($0), 0.012) }
        let rows = samples.map { standardized($0.features, mean: mean, scale: scale) }
        let terms = count + 1
        var system = Array(repeating: Array(repeating: 0.0, count: terms + 2), count: terms)
        for (row, sample) in zip(rows, samples) {
            let targetX = (sample.point.x - bounds.minX) / bounds.width
            let targetY = (sample.point.y - bounds.minY) / bounds.height
            for i in 0..<terms {
                for j in 0..<terms { system[i][j] += row[i] * row[j] }
                system[i][terms] += row[i] * targetX
                system[i][terms + 1] += row[i] * targetY
            }
        }
        for i in 1..<terms { system[i][i] += 0.30 }
        for pivot in 0..<terms {
            let divisor = system[pivot][pivot]
            guard divisor.isFinite, divisor > 1e-9 else { return nil }
            for j in pivot..<(terms + 2) { system[pivot][j] /= divisor }
            for i in 0..<terms where i != pivot {
                let factor = system[i][pivot]
                for j in pivot..<(terms + 2) { system[i][j] -= factor * system[pivot][j] }
            }
        }
        return GazeModel(mean: mean, scale: scale, rows: rows,
                         xWeights: system.map { $0[terms] }, yWeights: system.map { $0[terms + 1] })
    }

    func predict(_ features: [Double], in bounds: CGRect, checkRange: Bool = true) -> CGPoint? {
        guard features.count == mean.count, features.allSatisfy(\.isFinite) else { return nil }
        let row = Self.standardized(features, mean: mean, scale: scale)
        if checkRange {
            let distance = rows.map { reference in
                zip(reference, row).reduce(0.0) { $0 + pow($1.0 - $1.1, 2) }
            }.min() ?? .infinity
            guard distance <= 16 else { return nil }
        }
        let x = zip(row, xWeights).reduce(0.0) { $0 + $1.0 * $1.1 }
        let y = zip(row, yWeights).reduce(0.0) { $0 + $1.0 * $1.1 }
        guard x.isFinite, y.isFinite else { return nil }
        return CGPoint(x: bounds.minX + x * bounds.width, y: bounds.minY + y * bounds.height)
    }

    static func validation(_ samples: [CalibrationSample], desktop: Desktop) -> (displayMatch: Double, medianError: Double)? {
        guard !samples.isEmpty else { return nil }
        var correct = 0
        var errors: [Double] = []
        for (index, sample) in samples.enumerated() {
            var training = samples
            training.remove(at: index)
            guard let model = fit(training, in: desktop.bounds),
                  let point = model.predict(sample.features, in: desktop.bounds, checkRange: false) else { return nil }
            if desktop.hit(point)?.display.id == sample.display.id { correct += 1 }
            let frame = sample.display.frame
            let error = hypot((point.x - sample.point.x) / frame.width, (point.y - sample.point.y) / frame.height)
            errors.append(error)
        }
        return (Double(correct) / Double(samples.count), errors.sorted()[errors.count / 2])
    }

    private static func standardized(_ values: [Double], mean: [Double], scale: [Double]) -> [Double] {
        [1] + values.indices.map { (values[$0] - mean[$0]) / scale[$0] }
    }
}
