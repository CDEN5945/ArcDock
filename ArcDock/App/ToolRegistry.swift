import Foundation
import ArcDockCore

enum ToolRegistry {
    static let orderKey = "toolOrder"
    static let slotIDsKey = "toolSlotIDs"
    static let orderDidChange = Notification.Name("ArcDockToolOrderDidChange")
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
    static let passwordGeneratorToolID = "password-generator"
    static let jsonFormatterToolID = "json-formatter"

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
            QuickNoteTool(),
            PasswordGeneratorTool(),
            JSONFormatterTool()
        ]
    }

    @MainActor
    static var orderedTools: [any ToolProtocol] {
        let tools = tools
        let savedIDs = UserDefaults.standard.stringArray(forKey: orderKey) ?? []
        let byID = Dictionary(uniqueKeysWithValues: tools.map { ($0.id, $0) })
        let ordered = savedIDs.compactMap { byID[$0] }
        let includedIDs = Set(ordered.map(\.id))
        return ordered + tools.filter { !includedIDs.contains($0.id) }
    }

    @MainActor
    static var slotIDs: [String] {
        let tools = tools
        let toolIDs = Set(tools.map(\.id))
        guard let savedIDs = UserDefaults.standard.stringArray(forKey: slotIDsKey) else {
            return Array(orderedTools.prefix(CircularDockGeometry.itemCount).map(\.id))
                + Array(repeating: "", count: max(0, CircularDockGeometry.itemCount - tools.count))
        }

        var seen = Set<String>()
        return (0..<CircularDockGeometry.itemCount).map { index in
            guard savedIDs.indices.contains(index) else { return "" }
            let id = savedIDs[index]
            guard !id.isEmpty, toolIDs.contains(id), seen.insert(id).inserted else { return "" }
            return id
        }
    }

    @MainActor
    static var availableTools: [any ToolProtocol] {
        let assignedIDs = Set(slotIDs.filter { !$0.isEmpty })
        return orderedTools.filter { !assignedIDs.contains($0.id) }
    }

    @MainActor
    static func saveSlotIDs(_ ids: [String]) {
        var seen = Set<String>()
        let toolIDs = Set(tools.map(\.id))
        let normalized = (0..<CircularDockGeometry.itemCount).map { index in
            guard ids.indices.contains(index) else { return "" }
            let id = ids[index]
            guard !id.isEmpty, toolIDs.contains(id), seen.insert(id).inserted else { return "" }
            return id
        }
        UserDefaults.standard.set(normalized, forKey: slotIDsKey)
        NotificationCenter.default.post(name: orderDidChange, object: nil)
    }

    @MainActor
    static var dockItems: [CircularDockItem] {
        let toolsByID = Dictionary(uniqueKeysWithValues: tools.map { ($0.id, $0) })
        return slotIDs.enumerated().map { index, id in
            let angle = .pi - Double(index) * CircularDockGeometry.itemStepAngle
            let tool = toolsByID[id]
            return CircularDockItem(
                id: id.isEmpty ? "empty-slot-\(index + 1)" : id,
                title: tool?.title ?? L10n.tr("(No Tool)"),
                symbol: tool?.symbol ?? "circle.dashed",
                angle: angle,
                isSelected: index == 0
            )
        }
    }

    @MainActor
    static func tool(id: String) -> (any ToolProtocol)? {
        tools.first(where: { $0.id == id })
    }
}
