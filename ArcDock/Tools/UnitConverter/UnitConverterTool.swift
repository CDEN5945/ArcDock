import SwiftUI

@MainActor
struct UnitConverterTool: ToolProtocol {
    let id = "7"
    let title = L10n.tr("Unit Converter")
    let symbol = "arrow.left.arrow.right"
    
    func makeView(context: ToolContext) -> AnyView {
        AnyView(UnitConverterView(context: context))
    }
}
