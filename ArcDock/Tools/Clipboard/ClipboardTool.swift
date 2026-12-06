import SwiftUI

@MainActor
struct ClipboardTool: ToolProtocol {
    let id = "3"
    let title = L10n.tr("Clipboard")
    let symbol = "clipboard"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(ClipboardView(context: context))
    }
}
