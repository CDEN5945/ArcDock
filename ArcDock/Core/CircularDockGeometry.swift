import Foundation

public struct CircularDockGeometry: Equatable {
    public static let itemCount = 16
    public static let itemStepAngle = 2 * Double.pi / Double(itemCount)

    public let radius: Double
    public let centerOffset: Double
    public let orbitRadius: Double

    public init(screenHeight: Double) {
        radius = screenHeight * 248 / 1050
        centerOffset = screenHeight * 20.8 / 1050
        orbitRadius = radius * 0.85
    }

    public var visibleDepth: Double { radius - centerOffset }

    public func center(in size: CGSize) -> CGPoint {
        CGPoint(x: radius, y: size.height / 2)
    }

    public func contains(_ point: CGPoint, in size: CGSize) -> Bool {
        let circleCenter = center(in: size)
        let dx = point.x - circleCenter.x
        let dy = point.y - circleCenter.y
        return dx * dx + dy * dy <= radius * radius
    }

    public func itemPoint(angle: Double, in size: CGSize) -> CGPoint {
        let circleCenter = center(in: size)
        return CGPoint(
            x: circleCenter.x + orbitRadius * cos(angle),
            y: circleCenter.y + orbitRadius * sin(angle)
        )
    }

}

public struct CircularDockItem: Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let angle: Double
    public let isSelected: Bool

    public init(id: String, title: String, symbol: String, angle: Double, isSelected: Bool = false) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.angle = angle
        self.isSelected = isSelected
    }

    public static let referenceItems = (1...CircularDockGeometry.itemCount).map { index in
        let number = String(index)
        let title: String
        let symbol: String
        switch index {
        case 1:
            title = "Eyedropper"
            symbol = "eyedropper"
        case 2:
            title = "Screenshot"
            symbol = "viewfinder"
        case 3:
            title = "Clipboard"
            symbol = "clipboard"
        case 4:
            title = "Pixel Ruler"
            symbol = "ruler"
        default:
            title = number
            symbol = "circle.fill"
        }
        return CircularDockItem(
            id: number,
            title: title,
            symbol: symbol,
            angle: .pi - Double(index - 1) * CircularDockGeometry.itemStepAngle,
            isSelected: index == 1
        )
    }
}
