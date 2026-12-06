import SwiftUI

@MainActor
struct ScreenshotTool: ToolProtocol {
    let id = "2"
    let title = L10n.tr("Screenshot")
    let symbol = "viewfinder"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(ScreenshotView(context: context))
    }
}
