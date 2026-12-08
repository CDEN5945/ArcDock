import AppKit
import SwiftUI

@MainActor
private final class PixelRulerService: ObservableObject {
    @Published private(set) var measurement: String?
    @Published private(set) var isSelecting = false
    @Published private(set) var copied = false
    @Published var errorMessage: String?

    private var selectionPanel: NSPanel?

    func beginSelection(
        unit: PixelRulerUnit,
        showsScale: Bool,
        setToolUIVisible: @escaping (Bool) -> Void
    ) {
        guard !isSelecting else { return }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else {
            errorMessage = L10n.tr("Could Not Find Display for Pixel Ruler.")
            return
        }

        isSelecting = true
        copied = false
        setToolUIVisible(false)

        let panel = PixelRulerSelectionPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = false
        let inputModel = PixelRulerInputModel(
            displayScale: screen.backingScaleFactor,
            unit: unit,
            showsScale: showsScale,
            onComplete: { [weak self, weak panel] measurement in
                panel?.orderOut(nil)
                self?.selectionPanel = nil
                self?.measurement = measurement
                self?.isSelecting = false
                setToolUIVisible(true)
            },
            onCancel: { [weak self, weak panel] in
                panel?.orderOut(nil)
                self?.selectionPanel = nil
                self?.isSelecting = false
                setToolUIVisible(true)
            }
        )
        let inputView = PixelRulerInputView(
            frame: CGRect(origin: .zero, size: screen.frame.size),
            model: inputModel
        )
        panel.contentView = inputView
        selectionPanel = panel
        panel.makeKeyAndOrderFront(nil)
        let becameFirstResponder = panel.makeFirstResponder(inputView)
        DispatchQueue.main.async { [weak panel, weak inputView] in
            NSLog(
                "[PixelRuler] panel visible=\(panel?.isVisible ?? false) key=\(panel?.isKeyWindow ?? false) " +
                    "firstResponderSet=\(becameFirstResponder) firstResponderIsInput=\(panel?.firstResponder === inputView) " +
                    "frame=\(String(describing: panel?.frame)) content=\(String(describing: panel?.contentView?.frame)) " +
                    "host=\(String(describing: inputView?.frame))"
            )
        }
    }

    func copyMeasurement() {
        guard let measurement else { return }
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(measurement, forType: .string) else {
            errorMessage = L10n.tr("Could Not Copy Pixel Dimensions.")
            return
        }
        copied = true
    }
}

private final class PixelRulerSelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class PixelRulerInputModel: ObservableObject {
    @Published private(set) var selectionRect: CGRect?

    let displayScale: CGFloat
    let unit: PixelRulerUnit
    let showsScale: Bool
    let onComplete: (String) -> Void
    let onCancel: () -> Void

    private var startPoint: CGPoint?

    init(
        displayScale: CGFloat,
        unit: PixelRulerUnit,
        showsScale: Bool,
        onComplete: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.displayScale = displayScale
        self.unit = unit
        self.showsScale = showsScale
        self.onComplete = onComplete
        self.onCancel = onCancel
    }

    func begin(at point: CGPoint) {
        startPoint = point
        selectionRect = CGRect(origin: point, size: .zero)
        NSLog("[PixelRuler] input model begin at \(point)")
    }

    func update(to point: CGPoint) {
        guard let startPoint else { return }
        selectionRect = CGRect(
            x: min(startPoint.x, point.x),
            y: min(startPoint.y, point.y),
            width: abs(point.x - startPoint.x),
            height: abs(point.y - startPoint.y)
        )
    }

    func finish(at point: CGPoint) {
        update(to: point)
        guard let rect = selectionRect, rect.width > 0, rect.height > 0 else {
            startPoint = nil
            selectionRect = nil
            NSLog("[PixelRuler] input model ignored zero-size selection")
            return
        }

        let measurement = measurement(for: rect)
        NSLog("[PixelRuler] input model completed \(measurement)")
        onComplete(measurement)
    }

    func measurement(for rect: CGRect) -> String {
        let multiplier = unit == .backingPixels ? displayScale : 1
        let width = formatPixels(rect.width * multiplier)
        let height = formatPixels(rect.height * multiplier)
        let baseText = "\(width) × \(height) \(unit.suffix)"

        guard showsScale, displayScale > 1 else { return baseText }
        return "\(baseText) (@\(formatPixels(displayScale))x)"
    }

    func cancel() {
        NSLog("[PixelRuler] input model cancelled")
        onCancel()
    }

    private func formatPixels(_ pixels: CGFloat) -> String {
        let rounded = (pixels * 10).rounded() / 10
        if rounded.rounded() == rounded {
            return String(Int(rounded))
        }
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), Double(rounded))
    }
}

@MainActor
private final class PixelRulerInputView: NSView {
    private let model: PixelRulerInputModel
    private let renderingView: NSHostingView<PixelRulerSelectionOverlay>
    private var hasLoggedDrag = false
    private var isCrosshairPushed = false

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    init(frame: CGRect, model: PixelRulerInputModel) {
        self.model = model
        renderingView = NSHostingView(rootView: PixelRulerSelectionOverlay(model: model))
        super.init(frame: frame)

        renderingView.frame = bounds
        renderingView.autoresizingMask = [.width, .height]
        addSubview(renderingView)
        updateTrackingAreas()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            pushCrosshair()
        } else {
            popCrosshair()
        }
        NSLog(
            "[PixelRuler] input view attached window=\(String(describing: window)) " +
                "frame=\(frame) bounds=\(bounds) windowFrame=\(String(describing: window?.frame)) " +
                "key=\(window?.isKeyWindow ?? false)"
        )
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        NSLog("[PixelRuler] acceptsFirstMouse")
        return true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas {
            removeTrackingArea(area)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .cursorUpdate, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        discardCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        NSLog("[PixelRuler] resetCursorRects bounds=\(bounds)")
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func cursorUpdate(with event: NSEvent) {
        NSLog("[PixelRuler] cursorUpdate")
        NSCursor.crosshair.set()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func mouseEntered(with event: NSEvent) {
        NSLog("[PixelRuler] mouseEntered")
        NSCursor.crosshair.set()
    }

    override func mouseDown(with event: NSEvent) {
        hasLoggedDrag = false
        NSLog("[PixelRuler] input mouseDown at \(selectionPoint(from: event))")
        NSCursor.crosshair.set()
        model.begin(at: selectionPoint(from: event))
    }

    override func mouseDragged(with event: NSEvent) {
        if !hasLoggedDrag {
            NSLog("[PixelRuler] input mouseDragged")
            hasLoggedDrag = true
        }
        NSCursor.crosshair.set()
        model.update(to: selectionPoint(from: event))
    }

    override func mouseUp(with event: NSEvent) {
        NSLog("[PixelRuler] input mouseUp at \(selectionPoint(from: event))")
        popCrosshair()
        model.finish(at: selectionPoint(from: event))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            popCrosshair()
            model.cancel()
        } else {
            super.keyDown(with: event)
        }
    }

    private func pushCrosshair() {
        guard !isCrosshairPushed else { return }
        NSCursor.crosshair.push()
        NSCursor.crosshair.set()
        isCrosshairPushed = true
    }

    private func popCrosshair() {
        guard isCrosshairPushed else { return }
        NSCursor.pop()
        isCrosshairPushed = false
    }

    private func selectionPoint(from event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: point.x - bounds.minX, y: bounds.maxY - point.y)
    }
}

private struct PixelRulerSelectionOverlay: View {
    @ObservedObject var model: PixelRulerInputModel

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear

                if let rect = model.selectionRect {
                    Rectangle()
                        .fill(Color.blue.opacity(0.10))
                        .overlay(Rectangle().stroke(Color.blue, lineWidth: 1))
                        .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                        .position(x: rect.midX, y: rect.midY)

                    Text(measurement(for: rect))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color(red: 0.05, green: 0.30, blue: 0.68), in: RoundedRectangle(cornerRadius: 6))
                        .fixedSize()
                        .offset(
                            x: min(max(rect.minX, 0), max(0, geometry.size.width - 180)),
                            y: labelTop(for: rect, in: geometry.size)
                        )
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func measurement(for rect: CGRect) -> String {
        model.measurement(for: rect)
    }

    private func labelTop(for rect: CGRect, in size: CGSize) -> CGFloat {
        if rect.minY >= 32 {
            return rect.minY - 30
        }
        if rect.maxY + 32 <= size.height {
            return rect.maxY + 2
        }
        return rect.minY + 2
    }
}

struct PixelRulerView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @AppStorage(PixelRulerSettings.unitKey) private var unit = PixelRulerSettings.defaultUnit
    @AppStorage(PixelRulerSettings.showsScaleKey) private var showsScale = PixelRulerSettings.defaultShowsScale
    @StateObject private var service = PixelRulerService()

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Pixel Ruler"), systemImage: "ruler")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Pixel Ruler"))
            }

            Text(L10n.tr("Drag across the screen to measure pixel dimensions."))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button(L10n.tr("Measure Area"), systemImage: "ruler") {
                service.beginSelection(
                    unit: PixelRulerUnit(rawValue: unit) ?? .logicalPixels,
                    showsScale: showsScale,
                    setToolUIVisible: context.setToolUIVisible
                )
            }
                .buttonStyle(.borderedProminent)
                .disabled(service.isSelecting)

            if let measurement = service.measurement {
                HStack(spacing: 12) {
                    Text(measurement)
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                    Spacer()
                    Button(
                        service.copied ? L10n.tr("Copied") : L10n.tr("Copy Dimensions"),
                        systemImage: "document.on.document",
                        action: service.copyMeasurement
                    )
                        .buttonStyle(.bordered)
                }
                .padding(12)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            } else {
                Text(L10n.tr("No area measured"))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .alert(L10n.tr("Pixel Ruler Error"), isPresented: Binding(
            get: { service.errorMessage != nil },
            set: { if !$0 { service.errorMessage = nil } }
        )) {
            Button(L10n.tr("OK"), role: .cancel) { service.errorMessage = nil }
        } message: {
            Text(service.errorMessage ?? "")
        }
    }
}
