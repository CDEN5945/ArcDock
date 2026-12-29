import SwiftUI

@MainActor
struct Base64ConverterTool: ToolProtocol {
    let id = ToolRegistry.base64ConverterToolID
    let title = L10n.tr("Base64 Converter")
    let symbol = "character.textbox"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(Base64ConverterView(context: context))
    }
}
