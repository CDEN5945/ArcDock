import SwiftUI

@MainActor
struct FontDetectorTool: ToolProtocol {
    let id = "9"
    let title = L10n.tr("Font Detector")
    let symbol = "character.cursor.ibeam"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(FontDetectorView(context: context))
    }
}

