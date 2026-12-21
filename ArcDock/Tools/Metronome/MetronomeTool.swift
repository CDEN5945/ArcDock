import SwiftUI

@MainActor
struct MetronomeTool: ToolProtocol {
    let id = "6"
    let title = L10n.tr("Metronome")
    let symbol = "metronome"

    func makeView(context: ToolContext) -> AnyView {
        AnyView(MetronomeView(context: context))
    }
}
