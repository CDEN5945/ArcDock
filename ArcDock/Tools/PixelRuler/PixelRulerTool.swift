import SwiftUI

@MainActor
struct PixelRulerTool: ToolProtocol {
    let id = "4"
    let title = L10n.tr("Pixel Ruler")
    let symbol = "ruler"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(PixelRulerView(context: context))
    }
}
