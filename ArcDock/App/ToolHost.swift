import SwiftUI

@MainActor
struct ToolHost: View {
    let toolID: String
    let close: () -> Void
    let setToolUIVisible: (Bool) -> Void
    let setToolPreviewVisible: (Bool) -> Void

    private let tools: [any ToolProtocol] = [
        ColorPickerTool(),
        ScreenshotTool(),
        ClipboardTool(),
        PixelRulerTool()
    ]

    var body: some View {
        if let tool = tools.first(where: { $0.id == toolID }) {
            tool.makeView(context: ToolContext(
                close: close,
                setToolUIVisible: setToolUIVisible,
                setToolPreviewVisible: setToolPreviewVisible
            ))
        } else {
            ToolPlaceholderView(title: L10n.tr("Tool Unavailable"), symbol: "questionmark.circle", close: close)
        }
    }
}
