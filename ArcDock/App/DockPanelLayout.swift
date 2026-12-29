import AppKit
import ArcDockCore

enum DockPanelLayout {
    static func size(
        geometry: CircularDockGeometry,
        toolID: String?,
        screenshotPreviewVisible: Bool = false,
        clipboardPreviewVisible: Bool = false
    ) -> NSSize {
        guard let toolID else {
            return NSSize(width: geometry.visibleDepth, height: geometry.radius * 2)
        }

        switch toolID {
        case ToolRegistry.screenshotToolID:
            let width = UserDefaults.standard.double(forKey: ScreenshotPreviewSettings.widthKey)
            let height = screenshotPreviewVisible
                ? UserDefaults.standard.double(forKey: ScreenshotPreviewSettings.heightKey) + 250
                : 300
            return NSSize(width: width, height: height)
        case ToolRegistry.clipboardToolID:
            let width = UserDefaults.standard.double(forKey: ClipboardPreviewSettings.widthKey)
            let height = clipboardPreviewVisible
                ? UserDefaults.standard.double(forKey: ClipboardPreviewSettings.heightKey) + 100
                : 300
            return NSSize(width: width, height: height)
        case ToolRegistry.pixelRulerToolID:
            return NSSize(width: 400, height: 300)
        case ToolRegistry.screenAwakeToolID:
            return NSSize(width: 400, height: 100)
        case ToolRegistry.image2TextToolID:
            let screen = NSScreen.main ?? NSScreen.screens.first
            return NSSize(width: (screen?.frame.width ?? 1200) / 2, height: (screen?.frame.height ?? 800) / 2)
        case ToolRegistry.jsonFormatterToolID:
            return NSSize(width: 600, height: 300)
        default:
            return NSSize(width: 380, height: 300)
        }
    }

    static func frame(size: NSSize, on screen: NSScreen) -> NSRect {
        NSRect(
            x: screen.frame.maxX - size.width,
            y: screen.frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }
}
