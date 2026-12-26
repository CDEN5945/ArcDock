import SwiftUI

@MainActor
struct Image2TextTool: ToolProtocol {
    let id = "12"
    let title = L10n.tr("Image2Text")
    let symbol = "document.viewfinder"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(Image2TextView(context: context))
    }
}
