import AppKit
import SwiftUI

@MainActor
private final class PixelRulerService: ObservableObject {
    @Published private(set) var measurement: String?
    @Published private(set) var isSelecting = false
    @Published private(set) var copied = false
    @Published var errorMessage: String?

    private var selectionPanel: NSPanel?

    func beginSelection(setToolUIVisible: @escaping (Bool) -> Void) {
        guard !isSelecting else { return }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            errorMessage = L10n.tr("Allow Screen Recording Permission for Pixel Ruler.")
            return
        }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }),
              let displayNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            errorMessage = L10n.tr("Could Not Capture Screen for Pixel Ruler.")
            return
        }

        isSelecting = true
        copied = false
        setToolUIVisible(false)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard let image = CGDisplayCreateImage(CGDirectDisplayID(displayNumber.uint32Value)) else {
                self.isSelecting = false
                self.errorMessage = L10n.tr("Could Not Capture Screen for Pixel Ruler.")
                setToolUIVisible(true)
                return
            }

            let panel = NSPanel(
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
            panel.contentView = NSHostingView(rootView: PixelRulerSelectionView(
                image: image,
                screenFrame: screen.frame,
                onComplete: { [weak self, weak panel] width, height in
                    panel?.orderOut(nil)
                    self?.selectionPanel = nil
                    self?.measurement = "\(width)x\(height)"
                    self?.isSelecting = false
                    setToolUIVisible(true)
                },
                onCancel: { [weak self, weak panel] in
                    panel?.orderOut(nil)
                    self?.selectionPanel = nil
                    self?.isSelecting = false
                    setToolUIVisible(true)
                }
            ))
            self.selectionPanel = panel
            panel.orderFrontRegardless()
        }
    }

    func copyMeasurement() {
        guard let measurement else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(measurement, forType: .string)
        copied = true
    }
}

private struct PixelRulerSelectionView: View {
    let image: CGImage
    let screenFrame: CGRect
    let onComplete: (Int, Int) -> Void
    let onCancel: () -> Void

    @State private var startPoint: CGPoint?
    @State private var currentPoint: CGPoint?

    private var pixelsPerPointX: CGFloat { CGFloat(image.width) / screenFrame.width }
    private var pixelsPerPointY: CGFloat { CGFloat(image.height) / screenFrame.height }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.015)

                if let startPoint, let currentPoint {
                    let rect = selectionRect(from: startPoint, to: currentPoint)
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.16))
                        .overlay(Rectangle().stroke(.white, lineWidth: 1))
                        .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                        .position(x: rect.midX, y: rect.midY)

                    Text("\(pixelLength(rect.width, scale: pixelsPerPointX))x\(pixelLength(rect.height, scale: pixelsPerPointY))")
                        .font(.system(.caption, design: .monospaced, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.88), in: Rectangle())
                        .offset(x: rect.minX + 4, y: rect.minY + 4)
                }

                if let currentPoint, let magnifiedImage = magnifiedImage(at: currentPoint) {
                    Image(decorative: magnifiedImage, scale: 1)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 144, height: 144)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .shadow(color: .black, radius: 2)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white, lineWidth: 2))
                        .position(magnifierPosition(for: currentPoint, in: geometry.size))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let point = clamped(value.location, to: geometry.size)
                        if startPoint == nil {
                            startPoint = clamped(value.startLocation, to: geometry.size)
                        }
                        currentPoint = point
                    }
                    .onEnded { value in
                        let end = clamped(value.location, to: geometry.size)
                        guard let startPoint else { return }
                        let rect = selectionRect(from: startPoint, to: end)
                        guard rect.width > 0, rect.height > 0 else {
                            self.startPoint = nil
                            currentPoint = nil
                            return
                        }
                        onComplete(
                            pixelLength(rect.width, scale: pixelsPerPointX),
                            pixelLength(rect.height, scale: pixelsPerPointY)
                        )
                    }
            )
            .onExitCommand(perform: onCancel)
        }
        .frame(width: screenFrame.width, height: screenFrame.height)
    }

    private func selectionRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    private func pixelLength(_ points: CGFloat, scale: CGFloat) -> Int {
        max(1, Int((points * scale).rounded()))
    }

    private func clamped(_ point: CGPoint, to size: CGSize) -> CGPoint {
        CGPoint(x: min(max(point.x, 0), size.width), y: min(max(point.y, 0), size.height))
    }

    private func magnifierPosition(for point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: min(max(point.x + 96, 76), size.width - 76),
            y: min(max(point.y - 96, 76), size.height - 76)
        )
    }

    private func magnifiedImage(at point: CGPoint) -> CGImage? {
        let cropSide: CGFloat = 40
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let cropWidth = min(cropSide, width)
        let cropHeight = min(cropSide, height)
        let centerX = point.x * pixelsPerPointX
        let centerY = point.y * pixelsPerPointY
        let originX = min(max(centerX - cropWidth / 2, 0), width - cropWidth)
        let originY = min(max(centerY - cropHeight / 2, 0), height - cropHeight)
        return image.cropping(to: CGRect(x: originX, y: originY, width: cropWidth, height: cropHeight))
    }
}

struct PixelRulerView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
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
                service.beginSelection(setToolUIVisible: context.setToolUIVisible)
            }
                .buttonStyle(.borderedProminent)
                .disabled(service.isSelecting)

            if let measurement = service.measurement {
                HStack(spacing: 12) {
                    Text(measurement)
                        .font(.system(.title3, design: .monospaced, weight: .semibold))
                    Spacer()
                    Button(service.copied ? L10n.tr("Copied") : L10n.tr("Copy Dimensions"), systemImage: "document.on.document", action: service.copyMeasurement)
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
