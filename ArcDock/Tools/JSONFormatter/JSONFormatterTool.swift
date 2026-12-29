import SwiftUI

@MainActor
struct JSONFormatterTool: ToolProtocol {
    let id = ToolRegistry.jsonFormatterToolID
    let title = L10n.tr("JSON Formatter")
    let symbol = "curlybraces"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(JSONFormatterView(context: context))
    }
}
