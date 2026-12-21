import AppKit
import SwiftUI
import ScreenCaptureKit
import CoreImage

@MainActor
final class MagnifierView: ObservableObject {
    @Published private(set) var image: NSImage?
    @Published private(set) var rectangle = CGRect.zero
    @Published private(set) var rectangleSize = CGSize.zero
    @Published private(set) var zoom: CGFloat = 1

    private var panel: NSPanel?
    private var blockingPanels: [NSPanel] = []
    private var timer: Timer?
    private var scrollMonitor: Any?
    private var stream: SCStream?
    private var streamOutput: MagnifierStreamOutput?
    private var screen: NSScreen?
    private var latestFrame: CIImage?
    private let imageContext = CIContext()
    private var hiddenDisplayID: CGDirectDisplayID?
    private var isActive = false
    private var closeTool: (() -> Void)?

    func start(setToolUIVisible: @escaping (Bool) -> Void, close: @escaping () -> Void) {
        guard !isActive else { return }
        isActive = true
        closeTool = close
        setToolUIVisible(false)
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            DispatchQueue.main.async {
                guard let self else { return }
                self.adjustZoom(CGFloat(event.scrollingDeltaY))
            }
        }
        showPanel()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updatePointer() }
        }
    }

    func stop(setToolUIVisible: @escaping (Bool) -> Void) {
        guard isActive else { return }
        isActive = false
        timer?.invalidate()
        timer = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        if let hiddenDisplayID { CGDisplayShowCursor(hiddenDisplayID) }
        hiddenDisplayID = nil
        let stream = stream
        self.stream = nil
        Task { try? await stream?.stopCapture() }
        streamOutput = nil
        panel?.orderOut(nil)
        panel = nil
        blockingPanels.forEach { $0.orderOut(nil) }
        blockingPanels.removeAll()
        closeTool = nil
        setToolUIVisible(true)
    }

    private func showPanel() {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else { return }
        self.screen = screen
        rectangleSize = CGSize(width: screen.frame.width / 4, height: screen.frame.height / 4)
        let panel = MagnifierPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = false
        let inputView = MagnifierInputView(
            frame: CGRect(origin: .zero, size: screen.frame.size),
            rootView: MagnifierOverlay(model: self),
            onEscape: { [weak self] in self?.closeTool?() },
            onScroll: { [weak self] delta in self?.adjustZoom(delta) }
        )
        panel.contentView = inputView
        self.panel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(inputView)
        updateBlockingPanels(excluding: screen)
        Task { await startCapture(for: screen, panel: panel) }
    }

    private func updateBlockingPanels(excluding activeScreen: NSScreen) {
        blockingPanels.forEach { $0.orderOut(nil) }
        blockingPanels = NSScreen.screens.filter { $0 != activeScreen }.map { screen in
            let blocker = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            blocker.level = .screenSaver
            blocker.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            blocker.isOpaque = false
            blocker.backgroundColor = .clear
            blocker.hasShadow = false
            blocker.ignoresMouseEvents = false
            blocker.contentView = MagnifierBlockingInputView(frame: CGRect(origin: .zero, size: screen.frame.size))
            blocker.orderFrontRegardless()
            return blocker
        }
    }

    private func adjustZoom(_ delta: CGFloat) {
        zoom = min(5, max(1, zoom + delta * 0.02))
        updateMagnifiedArea()
    }

    private func updatePointer() {
        let point = NSEvent.mouseLocation
        guard let activeScreen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return }
        if screen != activeScreen {
            switchDisplay(to: activeScreen)
        }
        guard let screen = self.screen else { return }
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        if displayID != hiddenDisplayID {
            if let hiddenDisplayID { CGDisplayShowCursor(hiddenDisplayID) }
            if let displayID { CGDisplayHideCursor(displayID); hiddenDisplayID = displayID }
        }
        let width = screen.frame.width / 4
        let height = screen.frame.height / 4
        let x = min(max(point.x - screen.frame.minX - width / 2, 0), screen.frame.width - width)
        let y = min(max(screen.frame.maxY - point.y - height / 2, 0), screen.frame.height - height)
        rectangle = CGRect(x: x, y: y, width: width, height: height)
        updateMagnifiedArea()
    }

    private func switchDisplay(to screen: NSScreen) {
        let oldStream = stream
        stream = nil
        Task { try? await oldStream?.stopCapture() }
        streamOutput = nil
        latestFrame = nil
        self.screen = screen
        panel?.setFrame(screen.frame, display: true)
        updateBlockingPanels(excluding: screen)
        rectangleSize = CGSize(width: screen.frame.width / 4, height: screen.frame.height / 4)
        if let panel { Task { await startCapture(for: screen, panel: panel) } }
    }

    private func startCapture(for screen: NSScreen, panel: NSPanel) async {
        guard isActive,
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let content = try? await SCShareableContent.current,
              let display = content.displays.first(where: { $0.displayID == displayID }) else { return }
        let excludedWindows = content.windows.filter { $0.windowID == CGWindowID(panel.windowNumber) }
        let filter = SCContentFilter(display: display, excludingWindows: excludedWindows)
        let configuration = SCStreamConfiguration()
        configuration.width = display.width
        configuration.height = display.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.queueDepth = 3
        configuration.showsCursor = false
        let output = MagnifierStreamOutput { [weak self] frame in
            Task { @MainActor in
                self?.latestFrame = frame
            }
        }
        let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
        do {
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: DispatchQueue(label: "ArcDock.Magnifier.Frames"))
            try await stream.startCapture()
            guard isActive, self.screen == screen else { try? await stream.stopCapture(); return }
            self.streamOutput = output
            self.stream = stream
        } catch {
            NSLog("[Magnifier] Could not start screen capture: %@", String(describing: error))
        }
    }

    private func updateMagnifiedArea() {
        guard let frame = latestFrame, let screen else { return }
        let scaleX = frame.extent.width / screen.frame.width
        let scaleY = frame.extent.height / screen.frame.height
        let sourceWidth = rectangle.width * scaleX / zoom
        let sourceHeight = rectangle.height * scaleY / zoom
        let centerX = (rectangle.midX) * scaleX
        let centerY = frame.extent.maxY - (rectangle.midY) * scaleY
        let x = min(max(centerX - sourceWidth / 2, frame.extent.minX), frame.extent.maxX - sourceWidth)
        let y = min(max(centerY - sourceHeight / 2, frame.extent.minY), frame.extent.maxY - sourceHeight)
        let rect = CGRect(x: x, y: y, width: sourceWidth, height: sourceHeight).integral
        let cropped = frame.cropped(to: rect)
        guard let cgImage = imageContext.createCGImage(cropped, from: rect) else { return }
        image = NSImage(cgImage: cgImage, size: rectangleSize)
    }
}

private final class MagnifierStreamOutput: NSObject, SCStreamOutput {
    private let onFrame: (CIImage) -> Void
    init(onFrame: @escaping (CIImage) -> Void) {
        self.onFrame = onFrame
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard outputType == .screen,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onFrame(CIImage(cvPixelBuffer: pixelBuffer))
    }
}

@MainActor
private final class MagnifierPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class MagnifierInputView: NSView {
    private let hostingView: NSHostingView<MagnifierOverlay>
    private let onEscape: () -> Void
    private let onScroll: (CGFloat) -> Void

    init(frame: CGRect, rootView: MagnifierOverlay, onEscape: @escaping () -> Void, onScroll: @escaping (CGFloat) -> Void) {
        hostingView = NSHostingView(rootView: rootView)
        self.onEscape = onEscape
        self.onScroll = onScroll
        super.init(frame: frame)
        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        addSubview(hostingView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var acceptsFirstResponder: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}
    override func otherMouseUp(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) { onScroll(CGFloat(event.scrollingDeltaY)) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape() }
    }
}

@MainActor
private final class MagnifierBlockingInputView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}
    override func otherMouseUp(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
}

@MainActor
private struct MagnifierOverlay: View {
    @ObservedObject var model: MagnifierView

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let image = model.image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: model.rectangleSize.width, height: model.rectangleSize.height)
                    .overlay(Rectangle().stroke(.white, lineWidth: 2))
                    .overlay(alignment: .bottomTrailing) {
                        Text(L10n.tr("Scroll to zoom · Esc to exit"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
                            .padding(10)
                    }
                    .position(x: model.rectangle.midX, y: model.rectangle.midY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
struct MagnifierToolView: View {
    let context: ToolContext
    @StateObject private var model = MagnifierView()

    var body: some View {
        Color.clear
            .onAppear { model.start(setToolUIVisible: context.setToolUIVisible, close: context.close) }
            .onDisappear { model.stop(setToolUIVisible: context.setToolUIVisible) }
    }
}
