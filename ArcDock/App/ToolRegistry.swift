import ArcDockCore

enum ToolRegistry {
    static let screenshotToolID = "2"
    static let clipboardToolID = "3"
    static let pixelRulerToolID = "4"

    @MainActor
    static var tools: [any ToolProtocol] {
        [
            ColorPickerTool(),
            ScreenshotTool(),
            ClipboardTool(),
            PixelRulerTool()
        ]
    }

    @MainActor
    static var dockItems: [CircularDockItem] {
        (1...CircularDockGeometry.itemCount).map { index in
            let id = String(index)
            let angle = .pi - Double(index - 1) * CircularDockGeometry.itemStepAngle
            if let tool = tools.first(where: { $0.id == id }) {
                return CircularDockItem(
                    id: tool.id,
                    title: tool.title,
                    symbol: tool.symbol,
                    angle: angle,
                    isSelected: index == 1
                )
            }
            return CircularDockItem(
                id: id,
                title: id,
                symbol: "circle.fill",
                angle: angle,
                isSelected: index == 1
            )
        }
    }

    @MainActor
    static func tool(id: String) -> (any ToolProtocol)? {
        tools.first(where: { $0.id == id })
    }
}
