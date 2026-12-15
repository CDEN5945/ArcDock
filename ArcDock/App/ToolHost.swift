import SwiftUI

@MainActor
struct ToolHost: View {
    let toolID: String
    let close: () -> Void
    let setToolUIVisible: (Bool) -> Void
    let setToolPreviewVisible: (Bool) -> Void

    var body: some View {
        if let tool = ToolRegistry.tool(id: toolID) {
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
