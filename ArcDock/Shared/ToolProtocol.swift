import SwiftUI

@MainActor
protocol ToolProtocol: Identifiable where ID == String {
    var id: String { get }
    var title: String { get }
    var symbol: String { get }
    func makeView(context: ToolContext) -> AnyView
}
