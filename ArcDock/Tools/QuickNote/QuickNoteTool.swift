import SwiftUI

@MainActor
struct QuickNoteTool: ToolProtocol {
    let id = ToolRegistry.quickNoteToolID
    let title = L10n.tr("Quick Note")
    let symbol = "note.text"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(QuickNoteView(context: context))
    }
}
