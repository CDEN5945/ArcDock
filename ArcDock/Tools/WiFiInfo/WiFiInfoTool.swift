import SwiftUI

@MainActor
struct WiFiInfoTool: ToolProtocol {
    let id = ToolRegistry.wifiInfoToolID
    let title = L10n.tr("Wi-Fi Info")
    let symbol = "wifi"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(WiFiInfoView(context: context))
    }
}
