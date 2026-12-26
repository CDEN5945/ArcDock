import SwiftUI
import AppKit
import ArcDockCore

struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    let geometry: CircularDockGeometry
    @ObservedObject var scrollModel: DockScrollModel
    let onToolPresentationChange: (Bool) -> Void
    let onToolUIVisibilityChange: (Bool) -> Void
    let onToolPreviewChange: (Bool) -> Void
    @State private var hasScreenshotPreview = false
    @State private var hasClipboardPreview = false
    @AppStorage(ScreenshotPreviewSettings.heightKey)
    private var screenshotPreviewHeight = ScreenshotPreviewSettings.defaultHeight
    @AppStorage(ScreenshotPreviewSettings.widthKey)
    private var screenshotPreviewWidth = ScreenshotPreviewSettings.defaultWidth
    @AppStorage(ClipboardPreviewSettings.heightKey)
    private var clipboardPreviewHeight = ClipboardPreviewSettings.defaultHeight
    @AppStorage(ClipboardPreviewSettings.widthKey)
    private var clipboardPreviewWidth = ClipboardPreviewSettings.defaultWidth

    init(
        geometry: CircularDockGeometry,
        scrollModel: DockScrollModel,
        onToolPresentationChange: @escaping (Bool) -> Void = { _ in },
        onToolUIVisibilityChange: @escaping (Bool) -> Void = { _ in },
        onToolPreviewChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.geometry = geometry
        self.scrollModel = scrollModel
        self.onToolPresentationChange = onToolPresentationChange
        self.onToolUIVisibilityChange = onToolUIVisibilityChange
        self.onToolPreviewChange = onToolPreviewChange
    }

    var body: some View {
        let _ = language
        let activeTool = scrollModel.activeToolID
        let panelSize = DockPanelLayout.size(
            geometry: geometry,
            toolID: activeTool,
            screenshotPreviewVisible: hasScreenshotPreview,
            clipboardPreviewVisible: hasClipboardPreview
        )
        Group {
            if let activeTool {
                ToolHost(
                    toolID: activeTool,
                    close: scrollModel.closeTool,
                    setToolUIVisible: onToolUIVisibilityChange,
                    setToolPreviewVisible: { isVisible in
                        if activeTool == ToolRegistry.screenshotToolID {
                            hasScreenshotPreview = isVisible
                        } else if activeTool == ToolRegistry.clipboardToolID {
                            hasClipboardPreview = isVisible
                        }
                    }
                )
            } else {
                ZStack {
                    Circle()
                        .fill(Color.black.opacity(NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : 0.76))
                        .overlay(Circle().stroke(Color.white.opacity(NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.5 : 0.12), lineWidth: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 2 : 1))
                        .frame(width: geometry.radius * 2, height: geometry.radius * 2)
                        .position(x: geometry.radius, y: geometry.radius)

                    ForEach(ToolRegistry.dockItems) { item in
                        let isSelected = scrollModel.highlightedItemID == item.id
                        OrbitAnchorLayout(
                            geometry: geometry,
                            angle: item.angle + scrollModel.rotationAngle
                        ) {
                            Button {
                                scrollModel.click(item.id)
                            } label: {
                                itemView(item, isSelected: isSelected)
                            }
                                .buttonStyle(.plain)
                                .onHover { inside in scrollModel.hover(inside ? item.id : nil) }
                                .accessibilityLabel(localizedDockTitle(item))
                                .accessibilityValue(isSelected ? L10n.tr("Selected") : L10n.tr("Not selected"))
                                .accessibilityHint(L10n.tr("Open the selected tool"))
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                                .focusable()
                        }
                    }
                }
            }
        }
        .frame(width: panelSize.width, height: panelSize.height)
        .clipped()
        .onChange(of: reduceMotion) { _, newValue in scrollModel.setReduceMotion(newValue) }
        .onAppear { scrollModel.setReduceMotion(reduceMotion) }
        .onChange(of: activeTool != nil) { _, isActive in
            onToolPresentationChange(isActive)
        }
        .onChange(of: hasScreenshotPreview) { _, isVisible in
            if activeTool == ToolRegistry.screenshotToolID {
                onToolPreviewChange(isVisible)
            }
        }
        .onChange(of: screenshotPreviewHeight) { _, _ in
            if activeTool == ToolRegistry.screenshotToolID && hasScreenshotPreview {
                onToolPreviewChange(true)
            }
        }
        .onChange(of: screenshotPreviewWidth) { _, _ in
            if activeTool == ToolRegistry.screenshotToolID {
                onToolPreviewChange(hasScreenshotPreview)
            }
        }
        .onChange(of: hasClipboardPreview) { _, isVisible in
            if activeTool == ToolRegistry.clipboardToolID {
                onToolPreviewChange(isVisible)
            }
        }
        .onChange(of: clipboardPreviewHeight) { _, _ in
            if activeTool == ToolRegistry.clipboardToolID && hasClipboardPreview {
                onToolPreviewChange(true)
            }
        }
        .onChange(of: clipboardPreviewWidth) { _, _ in
            if activeTool == ToolRegistry.clipboardToolID {
                onToolPreviewChange(hasClipboardPreview)
            }
        }
        .onChange(of: activeTool) { _, toolID in
            if toolID != ToolRegistry.screenshotToolID {
                hasScreenshotPreview = false
            }
            if toolID != ToolRegistry.clipboardToolID {
                hasClipboardPreview = false
            }
        }
    }

    private func itemView(_ item: CircularDockItem, isSelected: Bool) -> some View {
        HStack(spacing: isSelected ? 8 : 10) {
            Image(systemName: item.symbol)
                .font(.system(size: isSelected ? 24 : 17, weight: isSelected ? .semibold : .regular))
            Text(localizedDockTitle(item))
                .font(.system(size: isSelected ? 18 : 14, weight: isSelected ? .semibold : .medium))
                .fixedSize()
        }
        .foregroundStyle(Color.white.opacity(isSelected ? 1 : (NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.78 : 0.48)))
        .scaleEffect(isSelected ? 1 : 0.88)
        .accessibilityElement(children: .combine)
    }

    private func localizedDockTitle(_ item: CircularDockItem) -> String {
        switch item.id {
        case "1": return L10n.tr("Eyedropper")
        case "2": return L10n.tr("Screenshot")
        case "3": return L10n.tr("Clipboard")
        case "4": return L10n.tr("Pixel Ruler")
        case "5": return L10n.tr("Magnifier")
        case "6": return L10n.tr("Metronome")
        case "7": return L10n.tr("Unit Converter")
        case "8": return L10n.tr("Screen Awake")
        case "9": return L10n.tr("Font Detector")
        case "10": return L10n.tr("QR Maker")
        case "11": return L10n.tr("Text Cleaner")
        case "12": return L10n.tr("Image2Text")
        default: return item.title
        }
    }
}

private struct OrbitAnchorLayout: Layout {
    let geometry: CircularDockGeometry
    let angle: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(
            width: proposal.width ?? geometry.visibleDepth,
            height: proposal.height ?? geometry.radius * 2
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        let anchor = geometry.itemPoint(angle: angle, in: bounds.size)
        subview.place(
            at: CGPoint(x: bounds.minX + anchor.x, y: bounds.minY + anchor.y),
            anchor: .leading,
            proposal: .unspecified
        )
    }
}
