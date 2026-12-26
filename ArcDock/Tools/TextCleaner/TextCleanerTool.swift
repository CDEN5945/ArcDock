import SwiftUI

@MainActor
struct TextCleanerTool: ToolProtocol {
    let id = "11"
    let title = L10n.tr("Text Cleaner")
    let symbol = "sparkles"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(TextCleanerView(context: context))
    }
}

