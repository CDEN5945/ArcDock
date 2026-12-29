import SwiftUI

@MainActor
struct UnixTimestampTool: ToolProtocol {
    let id = ToolRegistry.unixTimestampToolID
    let title = L10n.tr("Unix Timestamp")
    let symbol = "clock.arrow.circlepath"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(UnixTimestampView(context: context))
    }
}
