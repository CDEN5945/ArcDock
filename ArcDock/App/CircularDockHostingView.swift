import AppKit
import ArcDockCore
import SwiftUI

final class CircularDockHostingView: NSHostingView<ContentView> {
    override func scrollWheel(with event: NSEvent) {
        if rootView.scrollModel.activeToolID == nil {
            rootView.scrollModel.handleScrollWheel(event)
        } else {
            super.scrollWheel(with: event)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if rootView.scrollModel.activeToolID != nil {
            return super.hitTest(point)
        }
        let localPoint = convert(point, from: superview)
        guard rootView.geometry.contains(localPoint, in: bounds.size) else { return nil }
        return super.hitTest(point)
    }
}
