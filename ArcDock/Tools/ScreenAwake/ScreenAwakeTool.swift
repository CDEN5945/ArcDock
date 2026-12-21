import SwiftUI

@MainActor
struct ScreenAwakeTool: ToolProtocol {
    let id = "8"
    let title = L10n.tr("Screen Awake")
    let symbol = "cup.and.saucer"
    
    func makeView(context: ToolContext) -> AnyView {
        AnyView(ScreenAwakeView(context: context))
    }
}
