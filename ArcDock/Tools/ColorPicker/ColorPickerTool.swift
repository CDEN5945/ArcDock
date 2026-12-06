import SwiftUI

@MainActor
struct ColorPickerTool: ToolProtocol {
    let id = "1"
    let title = L10n.tr("Eyedropper")
    let symbol = "eyedropper"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(ColorPickerView(context: context))
    }
}
