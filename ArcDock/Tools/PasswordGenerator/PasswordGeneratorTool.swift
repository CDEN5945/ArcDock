import SwiftUI

@MainActor
struct PasswordGeneratorTool: ToolProtocol {
    let id = ToolRegistry.passwordGeneratorToolID
    let title = L10n.tr("Password Generator")
    let symbol = "key"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(PasswordGeneratorView(context: context))
    }
}
