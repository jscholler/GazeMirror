import AVFoundation
import Vision
import OSLog

let gazeLog = Logger(subsystem: "com.playground.gazemirror", category: "tracking")

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "GazeMirror.capture", qos: .userInitiated)
    private let request = VNDetectFaceLandmarksRequest()
    private var cameraID: String?
    private var lastFrame = 0.0
    private var generation = 0

    enum Issue: String, Error, CaseIterable {
        case vision = "Face detection failed. Restart the camera."
        case face = "No face detected. Face the camera."
        case multiple = "More than one face in view."
        case eyes = "Eyes unclear. Move closer or improve lighting."
        case buffer = "Camera image unavailable."
    }

    private var lastReport = 0.0
    private var counts: [String: Int] = [:]
    var onFrame: ((Int, Result<[Double], Issue>) -> Void)?
    var onStart: ((Int, Result<String, CameraError>) -> Void)?

    enum CameraError: Error {
        case permission, unavailable

        var message: String {
            switch self {
            case .permission: "Allow GazeMirror in System Settings → Privacy & Security → Camera."
            case .unavailable: "Camera unavailable. Check that the MacBook lid is open."
            }
        }
    }

    func start(generation: Int) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            enqueueStart(generation)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted { self?.enqueueStart(generation) }
                else { self?.report(generation, .failure(.permission)) }
            }
        default:
            report(generation, .failure(.permission))
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func report(_ generation: Int, _ result: Result<String, CameraError>) {
        DispatchQueue.main.async { self.onStart?(generation, result) }
    }

    static var preferredDevice: AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            ?? AVCaptureDevice.default(for: .video)
    }

    private func enqueueStart(_ generation: Int) {
        queue.async {
            self.generation = generation
            if let cameraID = self.cameraID {
                self.session.startRunning()
                self.report(generation, self.session.isRunning ? .success(cameraID) : .failure(.unavailable))
                return
            }
            guard let device = Self.preferredDevice,
                  let input = try? AVCaptureDeviceInput(device: device) else {
                self.report(generation, .failure(.unavailable))
                return
            }
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            ]
            output.setSampleBufferDelegate(self, queue: self.queue)
            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(.hd1280x720) { self.session.sessionPreset = .hd1280x720 }
            guard self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                self.report(generation, .failure(.unavailable))
                return
            }
            self.session.addInput(input)
            guard self.session.canAddOutput(output) else {
                self.session.removeInput(input)
                self.session.commitConfiguration()
                self.report(generation, .failure(.unavailable))
                return
            }
            self.session.addOutput(output)
            self.session.commitConfiguration()
            self.cameraID = device.uniqueID
            self.session.startRunning()
            self.report(generation, self.session.isRunning ? .success(device.uniqueID) : .failure(.unavailable))
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastFrame >= 1.0 / 24, let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        lastFrame = now
        let values = features(from: buffer)
        switch values {
        case .success: counts["usable", default: 0] += 1
        case .failure(let issue): counts[issue.rawValue, default: 0] += 1
        }
        if now - lastReport >= 5 {
            gazeLog.notice("Frame counts: \(String(describing: self.counts), privacy: .public)")
            counts.removeAll()
            lastReport = now
        }
        let generation = generation
        DispatchQueue.main.async { self.onFrame?(generation, values) }
    }

    func captureOutput(_ output: AVCaptureOutput, didDrop sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        counts["dropped", default: 0] += 1
    }

    private func features(from buffer: CVPixelBuffer) -> Result<[Double], Issue> {
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
        do {
            try handler.perform([request])
        } catch {
            return .failure(.vision)
        }
        let faces = request.results?.filter { $0.confidence >= 0.5 && $0.boundingBox.width >= 0.08 } ?? []
        guard let face = faces.first else { return .failure(.face) }
        guard faces.count == 1 else { return .failure(.multiple) }
        guard let landmarks = face.landmarks else { return .failure(.eyes) }
        if face.pitch == nil || face.yaw == nil { counts["missing pose", default: 0] += 1 }

        guard CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return .failure(.buffer) }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let image = LumaImage(buffer) else { return .failure(.buffer) }
        let eyes = [
            eye(landmarks.leftEye, pupil: landmarks.leftPupil, face: face.boundingBox, image: image),
            eye(landmarks.rightEye, pupil: landmarks.rightPupil, face: face.boundingBox, image: image)
        ].compactMap { $0 }
        guard !eyes.isEmpty else { return .failure(.eyes) }
        if eyes.count == 1 { counts["single eye", default: 0] += 1 }
        let x = eyes.reduce(0.0) { $0 + $1.x } / Double(eyes.count)
        let y = eyes.reduce(0.0) { $0 + $1.y } / Double(eyes.count)
        return .success([x, y, face.yaw?.doubleValue ?? 0, face.pitch?.doubleValue ?? 0,
                         face.boundingBox.midX, face.boundingBox.midY, face.boundingBox.width])
    }

    private func eye(
        _ outline: VNFaceLandmarkRegion2D?, pupil: VNFaceLandmarkRegion2D?, face: CGRect, image: LumaImage
    ) -> CGPoint? {
        guard let outline else { return nil }
        func pixel(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (face.minX + point.x * face.width) * Double(image.width),
                    y: (1 - face.minY - point.y * face.height) * Double(image.height))
        }
        let points = outline.normalizedPoints.map(pixel)
        guard let left = points.min(by: { $0.x < $1.x }), let right = points.max(by: { $0.x < $1.x }),
              let low = points.map(\.y).min(), let high = points.map(\.y).max() else { return nil }
        let width = hypot(right.x - left.x, right.y - left.y)
        guard width >= 10, (high - low) / width > 0.14 else { return nil }
        let seed = pupil?.normalizedPoints.first.map(pixel)
            ?? CGPoint(x: (left.x + right.x) / 2, y: (low + high) / 2)
        let centroid = image.pupil(near: seed, outline: points, eyeWidth: width)
        guard centroid != nil || pupil?.normalizedPoints.first != nil else { return nil }
        let measured = centroid ?? seed
        let position = CGPoint(x: seed.x * 0.55 + measured.x * 0.45, y: seed.y * 0.55 + measured.y * 0.45)
        let x = (position.x - (left.x + right.x) / 2) / width
        let y = (position.y - (left.y + right.y) / 2) / width
        return CGPoint(x: x, y: y)
    }
}
