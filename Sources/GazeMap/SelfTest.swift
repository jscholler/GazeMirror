import Foundation

func runSelfTests() {
    let left = Display(id: 1, name: "Left", frame: CGRect(x: -1920, y: 280, width: 1920, height: 1080))
    let right = Display(id: 2, name: "Right", frame: CGRect(x: 0, y: 0, width: 1280, height: 800))
    let upper = Display(id: 3, name: "Upper", frame: CGRect(x: 200, y: 800, width: 800, height: 600))
    let layout = Desktop(displays: [left, right, upper])

    let upperMap = layout.mapRect(for: upper.frame, in: CGSize(width: 300, height: 170))
    let rightMap = layout.mapRect(for: right.frame, in: CGSize(width: 300, height: 170))
    precondition(upperMap.maxY == rightMap.minY)
    precondition(layout.hit(CGPoint(x: -300, y: 100)) == nil)
    precondition(layout.hit(left.point(x: 0.2, yFromTop: 0.2))?.region == "Upper left")
    precondition(layout.hit(upper.point(x: 0.8, yFromTop: 0.8))?.region == "Lower right")
    precondition(Desktop(displays: [upper, right, left]).signature == layout.signature)
    precondition(Desktop(displays: []).mapRect(for: .zero, in: CGSize(width: 10, height: 10)) == .zero)

    func features(_ point: CGPoint) -> [Double] {
        let x = point.x / 3200
        let y = point.y / 1400
        return [x * 0.35, y * 0.25, x, y, x * 0.15, y * 0.10, 0.20]
    }

    let samples = layout.displays.flatMap { display in
        [0.14, 0.5, 0.86].flatMap { x in
            [0.14, 0.5, 0.86].map { y in
                let point = display.point(x: x, yFromTop: y)
                return CalibrationSample(features: features(point), point: point, display: display)
            }
        }
    }
    let validation = GazeModel.validation(samples, desktop: layout)!
    precondition(validation.displayMatch >= 0.95)
    precondition(validation.medianError < 0.06)
    let fitted = GazeModel.fit(samples, in: layout.bounds)!
    let data = try! JSONEncoder().encode(fitted)
    let decoded = try! JSONDecoder().decode(GazeModel.self, from: data)
    let prediction = decoded.predict(features(upper.point(x: 0.69, yFromTop: 0.26)), in: layout.bounds)!
    precondition(layout.hit(prediction)?.display.id == upper.id)
    precondition(decoded.predict(Array(repeating: 10, count: 7), in: layout.bounds) == nil)
    precondition(decoded.predict([.nan], in: layout.bounds) == nil)
    let flatSamples = samples.map {
        CalibrationSample(features: Array(repeating: 0.2, count: 7), point: $0.point, display: $0.display)
    }
    let failedCalibration = GazeModel.validation(flatSamples, desktop: layout)!
    precondition(failedCalibration.displayMatch < 0.65)
    print("Passed display geometry, calibration validation, model persistence and range checks.")
}
