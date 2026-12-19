import AppKit
import SwiftUI
import OSLog
import AVFoundation

private final class CalibrationPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class AppController: NSObject, ObservableObject, NSApplicationDelegate, NSMenuDelegate {
    @Published private(set) var desktop = Desktop(displays: [])
    @Published private(set) var hit: GazeHit?
    @Published private(set) var running = false {
        didSet {
            resizeOverlay()
            updateMenuIcon()
        }
    }
    @Published private(set) var starting = false
    @Published private(set) var calibrating = false
    @Published private(set) var progress = 0.0
    @Published private(set) var targetInstruction = "Look here"
    @Published private(set) var calibrated = false { didSet { resizeOverlay() } }
    @Published private(set) var status = "Start the MacBook camera to begin."

    var hint: String {
        guard let hit else { return status }
        let repeats = desktop.displays.filter { $0.name == hit.display.name }.count > 1
        let name = repeats ? "\(hit.display.name) \((desktop.displays.firstIndex(of: hit.display) ?? 0) + 1)" : hit.display.name
        return "\(name) · \(hit.region)"
    }

    private let camera = Camera()
    private var cameraID: String?
    private var generation = 0
    private var model: GazeModel?
    private var overlay: NSPanel?
    private var statusItem: NSStatusItem?
    private var outsideClick: Any?
    private var closedPosition: CGPoint?
    @Published private(set) var drawerOpen = false

    var drawerHeight: CGFloat {
        guard drawerOpen else { return 0 }
        return running ? 116 : 84
    }

    var showsSetup: Bool { !running || !calibrated }
    static let setupHeight: CGFloat = 38

    private var overlaySize: CGSize {
        let width = showsSetup || drawerOpen ? max(mapSize.width, 204) : mapSize.width
        let height = mapSize.height + (showsSetup ? Self.setupHeight : 0) + drawerHeight
        return CGSize(width: width, height: height)
    }

    private func resizeOverlay() {
        guard let panel = overlay, panel.frame.size != overlaySize else { return }
        let anchor = closedPosition ?? CGPoint(x: panel.frame.minX, y: panel.frame.maxY)
        let top = anchor.y
        let left = anchor.x
        let area = panel.screen?.visibleFrame
        panel.setContentSize(overlaySize)
        if let area {
            panel.setFrameOrigin(CGPoint(
                x: max(area.minX, min(left, area.maxX - panel.frame.width)),
                y: max(area.minY, min(top, area.maxY) - panel.frame.height)
            ))
        }
    }

    private var mapSize: CGSize {
        let bounds = desktop.bounds
        guard !bounds.isNull, bounds.width > 0, bounds.height > 0 else {
            return CGSize(width: 180, height: 90)
        }
        let scale = min(192 / bounds.width, 100 / bounds.height)
        return CGSize(width: ceil(bounds.width * scale) + 12, height: ceil(bounds.height * scale) + 12)
    }

    func toggleControls() {
        if drawerOpen {
            hideControls()
            return
        }
        guard let overlay else { return }
        closedPosition = CGPoint(x: overlay.frame.minX, y: overlay.frame.maxY)
        drawerOpen = true
        resizeOverlay()
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hideControls()
        }
    }

    func hideControls() {
        guard drawerOpen else { return }
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        outsideClick = nil
        drawerOpen = false
        resizeOverlay()
        closedPosition = nil
    }

    private func installMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        statusItem = item
        updateMenuIcon()
    }

    private func updateMenuIcon() {
        guard let button = statusItem?.button else { return }
        let label = running ? "GazeMirror · Camera on" : "GazeMirror · Camera off"
        button.image = NSImage(systemSymbolName: running ? "eye.fill" : "eye.slash",
                               accessibilityDescription: label)
        button.toolTip = label
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        hideControls()
        menu.removeAllItems()
        func add(_ title: String, _ symbol: String, _ action: Selector, enabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.isEnabled = enabled
        }
        let cameraTitle = starting ? "Starting…" : (running ? "Stop" : "Start eye tracking")
        add(cameraTitle, running ? "stop.fill" : "play.fill", #selector(toggleCamera), enabled: !starting)
        if calibrating {
            add("Cancel calibration", "xmark.circle", #selector(cancelCalibration))
        } else {
            add(calibrated ? "Recalibrate" : "Calibrate", "scope", #selector(beginCalibration),
                enabled: running && !desktop.displays.isEmpty)
        }
        menu.addItem(.separator())
        add("Quit GazeMirror", "power", #selector(quit))
    }

    private var targetPanel: CalibrationPanel?
    private var watchdog: Timer?
    private var lastFrame = 0.0
    private var lastEyes = 0.0
    private var session: CalibrationSession?
    private var candidateDisplay: UInt32?
    private var candidateCount = 0

    private struct SavedModel: Codable {
        let layout: [String]
        let camera: String
        let model: GazeModel
    }

    private struct CalibrationSession {
        let targets: [(Display, CGPoint)]
        var samples: [CalibrationSample] = []
        var frames: [[Double]] = []
        var shown = 0.0
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        importLegacyPreferences()
        camera.onStart = { [weak self] generation, result in self?.cameraStarted(generation, result) }
        camera.onFrame = { [weak self] generation, values in self?.received(generation, values) }
        cameraID = Camera.preferredDevice?.uniqueID
        refreshDisplays()
        makeOverlay()
        installMenuBarItem()
        if CommandLine.arguments.contains("--resume-camera"),
           AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
            toggleCamera()
        }
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkCamera() }
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        refreshDisplays()
    }

    @objc func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        hideControls()
        watchdog?.invalidate()
        camera.stop()
    }

    private func refreshDisplays() {
        let updated = Desktop(displays: NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return Display(id: id.uint32Value, name: screen.localizedName, frame: screen.frame)
        })
        guard updated.displays != desktop.displays else { return }
        let layoutChanged = updated.signature != desktop.signature
        desktop = updated
        if layoutChanged {
            hideControls()
            removeCalibration()
            clearHit()
            restoreCalibration()
            if running { status = calibrated ? "Finding gaze…" : "Display layout changed. Calibrate to continue." }
        }
        resizeOverlay()
        if let overlay, !updated.displays.contains(where: { $0.frame.intersects(overlay.frame) }) {
            placeOverlay(overlay)
        }
    }

    private func makeOverlay() {
        let host = NSHostingView(rootView: OverlayView(controller: self))
        host.sizingOptions = []
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: overlaySize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // AppKit can remap a saved frame to a different same-sized display.
        // Prefer its absolute top-left corner while it is still on the desktop.
        let savedFrame = UserDefaults.standard.string(forKey: "NSWindow Frame GazeMirrorOverlay")
        panel.setFrameAutosaveName("GazeMirrorOverlay")
        panel.setContentSize(overlaySize)
        if let savedFrame, let corner = Self.savedCorner(savedFrame),
           desktop.displays.contains(where: { $0.frame.contains(CGPoint(x: corner.x, y: corner.y - 1)) }) {
            panel.setFrameTopLeftPoint(corner)
        } else {
            placeOverlay(panel)
        }
        if let screen = panel.screen {
            let area = screen.visibleFrame
            panel.setFrameOrigin(CGPoint(
                x: max(area.minX, min(panel.frame.minX, area.maxX - panel.frame.width)),
                y: max(area.minY, min(panel.frame.minY, area.maxY - panel.frame.height))
            ))
        } else {
            placeOverlay(panel)
        }
        overlay = panel
        panel.orderFrontRegardless()
    }

    static func savedCorner(_ frame: String) -> CGPoint? {
        let fields = frame.split(separator: " ")
        guard fields.count >= 4, let x = Double(fields[0]), let y = Double(fields[1]),
              let height = Double(fields[3]), x.isFinite, (y + height).isFinite else { return nil }
        return CGPoint(x: x, y: y + height)
    }

    private func placeOverlay(_ panel: NSPanel) {
        guard let frame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        panel.setFrameOrigin(CGPoint(x: frame.maxX - panel.frame.width - 22, y: frame.maxY - panel.frame.height - 22))
    }

    func resetEverything() {
        guard !starting else { return }
        hideControls()
        if running { toggleCamera() }
        UserDefaults.standard.removeObject(forKey: "calibration.v1")
        model = nil
        calibrated = false
        status = "Start the MacBook camera to begin."
        if let overlay {
            placeOverlay(overlay)
            overlay.saveFrame(usingName: "GazeMirrorOverlay")
        }
    }

    @objc func toggleCamera() {
        guard !starting else { return }
        generation += 1
        if running {
            removeCalibration()
            running = false
            clearHit()
            status = "Camera stopped"
            hideControls()
            camera.stop()
        } else {
            hideControls()
            starting = true
            status = "Waiting for camera…"
            camera.start(generation: generation)
        }
    }

    private func cameraStarted(_ request: Int, _ result: Result<String, Camera.CameraError>) {
        guard generation == request else { return }
        starting = false
        switch result {
        case .failure(let error):
            status = error.message
            if !drawerOpen { toggleControls() }
        case .success(let id):
            cameraID = id
            restoreCalibration()
            lastFrame = ProcessInfo.processInfo.systemUptime
            lastEyes = 0
            running = true
            status = calibrated ? "Finding gaze…" : "Calibrate to map gaze to your displays."
        }
    }

    // Import only the two preferences used by the previous app. A reset must
    // never bring back an old calibration on the next launch.
    private func importLegacyPreferences() {
        let defaults = UserDefaults.standard
        let marker = "legacyPreferencesImported"
        guard !defaults.bool(forKey: marker) else { return }
        let legacy = defaults.persistentDomain(forName: "com.playground.gazemap")
        if defaults.object(forKey: "calibration.v1") == nil,
           let data = legacy?["calibration.v1"] as? Data {
            defaults.set(data, forKey: "calibration.v1")
        }
        let key = "NSWindow Frame GazeMirrorOverlay"
        if defaults.object(forKey: key) == nil,
           let frame = legacy?["NSWindow Frame GazeMapOverlay"] as? String {
            defaults.set(frame, forKey: key)
        }
        defaults.set(true, forKey: marker)
    }

    private func restoreCalibration() {
        model = nil
        if let cameraID, let data = UserDefaults.standard.data(forKey: "calibration.v1"),
           let saved = try? JSONDecoder().decode(SavedModel.self, from: data),
           saved.camera == cameraID, saved.layout == desktop.signature {
            model = saved.model
        }
        calibrated = model != nil
    }

    @objc func beginCalibration() {
        guard running, !calibrating, !desktop.displays.isEmpty else { return }
        hideControls()
        let positions = [(0.5, 0.5), (0.14, 0.14), (0.86, 0.86), (0.86, 0.14), (0.14, 0.86),
                         (0.5, 0.14), (0.86, 0.5), (0.5, 0.86), (0.14, 0.5)]
        let targets = desktop.displays.flatMap { display in
            positions.map { (display, display.point(x: $0.0, yFromTop: $0.1)) }
        }
        session = CalibrationSession(targets: targets)
        calibrating = true
        clearHit()
        status = "Calibrating"
        showTarget()
    }

    @objc func cancelCalibration() {
        removeCalibration()
        status = calibrated ? "Finding gaze…" : "Calibration canceled."
    }

    private func removeCalibration() {
        targetPanel?.orderOut(nil)
        targetPanel = nil
        session = nil
        calibrating = false
    }

    private func showTarget() {
        guard let session else { return }
        targetPanel?.orderOut(nil)
        let index = session.samples.count
        let (display, target) = session.targets[index]
        gazeLog.notice("Showing target \(index + 1) of \(session.targets.count)")
        progress = 0
        targetInstruction = "Look here"
        let panel = CalibrationPanel(contentRect: display.frame, styleMask: [.borderless],
                                     backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: TargetView(
            controller: self, display: display, target: target, step: index + 1, total: session.targets.count
        ))
        panel.setFrame(display.frame, display: true)
        targetPanel = panel
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        self.session?.shown = ProcessInfo.processInfo.systemUptime
    }

    private func collect(_ values: [Double], at now: Double) {
        guard let shown = session?.shown, now - shown >= 0.65 else { return }
        session?.frames.append(values)
        guard let session else { return }
        let count = session.frames.count
        progress = min(1, Double(count) / 13)
        targetInstruction = "Tracking · \(count) of 13"
        guard count >= 13 else { return }
        let median = values.indices.map { column in session.frames.map { $0[column] }.sorted()[count / 2] }
        let (display, point) = session.targets[session.samples.count]
        self.session?.samples.append(CalibrationSample(features: median, point: point, display: display))
        self.session?.frames.removeAll()
        if indexOfNextTarget < session.targets.count {
            showTarget()
        } else {
            finishCalibration()
        }
    }

    private var indexOfNextTarget: Int { session?.samples.count ?? 0 }

    private func finishCalibration() {
        guard let samples = session?.samples else { return }
        removeCalibration()
        let check = GazeModel.validation(samples, desktop: desktop)
        gazeLog.notice("Calibration display match \(check?.displayMatch ?? -1), median error \(check?.medianError ?? -1)")
        guard let cameraID, let validation = check,
              validation.displayMatch >= 0.65, validation.medianError <= 0.28,
              let fitted = GazeModel.fit(samples, in: desktop.bounds) else {
            status = "Calibration was uncertain. Try again with steady lighting."
            return
        }
        model = fitted
        calibrated = true
        status = "Finding gaze…"
        let saved = SavedModel(layout: desktop.signature, camera: cameraID, model: fitted)
        if let encoded = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(encoded, forKey: "calibration.v1")
        }
    }

    private func checkCamera() {
        guard running else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastFrame > 1.8 {
            if status != "Camera interrupted" {
                gazeLog.notice("Camera stopped delivering frames")
                status = "Camera interrupted"
            }
            clearHit()
            if calibrating {
                targetInstruction = "Camera interrupted. Waiting for frames…"
                session?.frames.removeAll()
                progress = 0
            }
        }
    }

    private func received(_ request: Int, _ result: Result<[Double], Camera.Issue>) {
        guard running, request == generation else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastFrame = now
        let values: [Double]
        switch result {
        case .failure(let issue):
            guard now - lastEyes > 0.55 else { return }
            clearHit()
            if calibrating {
                if targetInstruction != issue.rawValue { targetInstruction = issue.rawValue }
                if now - lastEyes > 2 && progress > 0 {
                    session?.frames.removeAll()
                    progress = 0
                }
            } else if status != issue.rawValue {
                status = issue.rawValue
            }
            return
        case .success(let features):
            values = features
        }
        lastEyes = now
        if calibrating {
            collect(values, at: now)
            return
        }
        guard let model else {
            if Camera.Issue.allCases.contains(where: { $0.rawValue == status }) || status == "Camera interrupted" {
                status = "Eyes detected. Select Calibrate."
            }
            return
        }
        guard let point = model.predict(values, in: desktop.bounds), let next = desktop.hit(point) else {
            clearHit()
            status = "Gaze outside calibrated displays"
            return
        }
        if let hit, hit.display.id == next.display.id {
            candidateDisplay = nil
            candidateCount = 0
            self.hit = GazeHit(display: next.display, point: CGPoint(
                x: hit.point.x * 0.62 + point.x * 0.38,
                y: hit.point.y * 0.62 + point.y * 0.38
            ))
            return
        }
        if candidateDisplay == next.display.id { candidateCount += 1 }
        else {
            candidateDisplay = next.display.id
            candidateCount = 1
        }
        if candidateCount >= 3 { hit = next }
    }

    private func clearHit() {
        if hit != nil { hit = nil }
        candidateDisplay = nil
        candidateCount = 0
    }
}
