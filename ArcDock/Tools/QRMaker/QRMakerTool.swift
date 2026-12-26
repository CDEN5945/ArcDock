import SwiftUI

@MainActor
struct QRMakerTool: ToolProtocol {
    let id = "10"
    let title = L10n.tr("QR Maker")
    let symbol = "qrcode"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(QRMakerView(context: context))
    }
}
