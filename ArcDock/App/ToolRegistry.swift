import ArcDockCore

enum ToolRegistry {
    static let colorPickerToolID = "1"
    static let screenshotToolID = "2"
    static let clipboardToolID = "3"
    static let pixelRulerToolID = "4"
    static let magnifierToolID = "5"
    static let metronomeToolID = "6"
    static let unitConverterToolID = "7"
    static let screenAwakeToolID = "8"
    static let fontDetectorToolID = "9"
    static let QRMakerToolID = "10"
    static let textCleanerToolID = "11"
    static let image2TextToolID = "12"
    static let wifiInfoToolID = "13"
    static let base64ConverterToolID = "14"
    static let unixTimestampToolID = "15"
    static let quickNoteToolID = "16"

    @MainActor
    static var tools: [any ToolProtocol] {
        [
            ColorPickerTool(),
            ScreenshotTool(),
            ClipboardTool(),
            PixelRulerTool(),
            MagnifierTool(),
            MetronomeTool(),
            UnitConverterTool(),
            ScreenAwakeTool(),
            FontDetectorTool(),
            QRMakerTool(),
            TextCleanerTool(),
            Image2TextTool(),
            WiFiInfoTool(),
            Base64ConverterTool(),
            UnixTimestampTool(),
            QuickNoteTool()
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
