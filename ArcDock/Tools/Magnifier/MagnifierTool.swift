import SwiftUI

@MainActor
struct MagnifierTool: ToolProtocol {
    let id = "5"
    let title = L10n.tr("Magnifier")
    let symbol = "magnifyingglass"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(MagnifierToolView(context: context))
    }
}
