import AppKit
import SwiftUI

private let mint = Color(red: 0.42, green: 0.94, blue: 0.78)

private struct MapInteraction: NSViewRepresentable {
    let controller: AppController

    final class MapView: NSView {
        weak var controller: AppController?
        private var start: CGPoint?
        private var origin = CGPoint.zero
        private var dragging = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            start = window?.convertPoint(toScreen: event.locationInWindow)
            origin = window?.frame.origin ?? .zero
            dragging = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start, let location = window?.convertPoint(toScreen: event.locationInWindow) else { return }
            let dx = location.x - start.x
            let dy = location.y - start.y
            guard dragging || hypot(dx, dy) >= 3 else { return }
            if !dragging {
                controller?.hideControls()
                origin = window?.frame.origin ?? origin
            }
            dragging = true
            window?.setFrameOrigin(CGPoint(x: origin.x + dx, y: origin.y + dy))
        }

        override func mouseUp(with event: NSEvent) {
            if start != nil && !dragging { controller?.toggleControls() }
            start = nil
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }

    func makeNSView(context: Context) -> MapView {
        let view = MapView()
        view.controller = controller
        return view
    }

    func updateNSView(_ view: MapView, context: Context) {}
}

struct OverlayView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(spacing: 0) {
            map
            if controller.showsSetup {
                HStack(spacing: 6) {
                    if controller.running {
                        Label("Started", systemImage: "checkmark.square.fill")
                            .foregroundStyle(mint)
                            .frame(maxWidth: .infinity)
                    } else {
                        let title = controller.calibrated ? "Start eye tracking" : "1  Start"
                        Button(controller.starting ? "Starting…" : title, action: controller.toggleCamera)
                            .disabled(controller.starting)
                    }
                    if !controller.calibrated {
                        Button("2  Calibrate", action: controller.beginCalibration)
                            .disabled(!controller.running || controller.calibrating || controller.desktop.displays.isEmpty)
                    }
                }
                .buttonStyle(SetupButtonStyle())
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
                .frame(height: AppController.setupHeight)
                .background { MapInteraction(controller: controller) }
            }
            if controller.drawerOpen {
                ControlsView(controller: controller)
                    .frame(height: controller.drawerHeight)
            }
        }
        .background(Color(red: 0.055, green: 0.075, blue: 0.090), in: RoundedRectangle(cornerRadius: 9))
        .preferredColorScheme(.dark)
    }

    private var map: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color(red: 0.055, green: 0.075, blue: 0.090)
                ForEach(controller.desktop.displays, id: \.id) { display in
                    let area = controller.desktop.mapRect(for: display.frame, in: geometry.size)
                    let active = display.id == controller.hit?.display.id
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(active ? mint.opacity(0.19) : .white.opacity(0.07))
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(active ? mint.opacity(0.88) : .white.opacity(0.22))
                        if active, let hit = controller.hit {
                            Circle().fill(mint.opacity(0.20))
                                .frame(width: 20, height: 20)
                                .overlay { Circle().fill(mint).frame(width: 7, height: 7) }
                                .position(x: area.width * hit.x, y: area.height * hit.y)
                        }
                    }
                    .frame(width: area.width, height: area.height)
                    .offset(x: area.minX, y: area.minY)
                }
            }
        }
        .padding(6)
        .overlay { MapInteraction(controller: controller) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("GazeMirror controls")
        .accessibilityValue(controller.hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { controller.toggleControls() }
    }
}

private struct SetupButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 28)
            .foregroundStyle(enabled ? Color.black : Color.white.opacity(0.55))
            .background(enabled ? mint : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

private struct ControlsView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 7) {
                Circle()
                    .fill(controller.hit == nil ? Color.white.opacity(0.38) : mint)
                    .frame(width: 6, height: 6)
                Text(controller.hint)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Collapse", systemImage: "chevron.up", action: controller.hideControls)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            }
            .frame(height: 48)

            if controller.running {
                HStack(spacing: 6) {
                    Button("Stop", systemImage: "stop.fill", action: controller.toggleCamera)
                    if controller.calibrated {
                        Button("Recalibrate", systemImage: "scope", action: controller.beginCalibration)
                            .disabled(controller.calibrating || controller.desktop.displays.isEmpty)
                    }
                }
                .buttonStyle(DrawerButtonStyle())
                .frame(height: 32)
            }
            HStack {
                Button("Reset everything", action: controller.resetEverything)
                    .disabled(controller.starting)
                    .help("Stop the camera, clear calibration and restore the map position")
                Spacer()
                Button("Quit", action: controller.quit)
                    .help("Quit GazeMirror")
            }
            .foregroundStyle(.secondary)
            .frame(height: 34)
        }
        .font(.system(size: 11, weight: .medium))
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
    }
}

private struct DrawerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(.white.opacity(configuration.isPressed ? 0.18 : 0.09), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
    }
}

struct TargetView: View {
    @ObservedObject var controller: AppController
    let display: Display
    let target: CGPoint
    let step: Int
    let total: Int

    var body: some View {
        let x = target.x - display.frame.minX
        let y = display.frame.maxY - target.y
        ZStack(alignment: .top) {
            Color(red: 0.06, green: 0.08, blue: 0.10)
            Circle()
                .strokeBorder(mint.opacity(0.24), lineWidth: 1)
                .frame(width: 38, height: 38)
                .overlay {
                    Circle()
                        .trim(from: 0, to: controller.progress)
                        .stroke(mint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(1)
                }
                .overlay { Circle().fill(mint).frame(width: 9, height: 9) }
                .position(x: x, y: y)
            Text(controller.targetInstruction)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(controller.progress > 0 ? mint : .white)
                .multilineTextAlignment(.center)
                .frame(width: min(300, display.frame.width))
                .position(x: max(150, min(display.frame.width - 150, x)),
                          y: y + (y > display.frame.height * 0.75 ? -50 : 50))

            VStack(spacing: 9) {
                Text("\(display.name) · Target \(step) of \(total)")
                    .font(.system(size: 17, weight: .semibold))
                Text("Follow the dot. Each target advances automatically.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.75))
                Button("Cancel", action: controller.cancelCalibration)
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.small)
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 12))
            .frame(maxHeight: .infinity, alignment: y < display.frame.height * 0.45 ? .bottom : .top)
            .padding(.vertical, min(38, display.frame.height * 0.05))
        }
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }
}
