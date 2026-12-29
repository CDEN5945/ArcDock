import XCTest
import ArcDockCore

final class ArcDockTests: XCTestCase {
    func testDisplayName() {
        XCTAssertEqual(ArcDockIdentity.displayName, "ArcDock")
    }

    func testPixelRulerIsAvailableInDock() {
        let pixelRuler = CircularDockItem.referenceItems.first { $0.id == "4" }

        XCTAssertEqual(pixelRuler?.title, "Pixel Ruler")
        XCTAssertEqual(pixelRuler?.symbol, "ruler")
    }

    func testCircularDockReferenceGeometry() {
        let geometry = CircularDockGeometry(screenHeight: 1050)
        XCTAssertEqual(geometry.radius, 248, accuracy: 0.001)
        XCTAssertEqual(geometry.visibleDepth, 227.2, accuracy: 0.001)
        XCTAssertEqual(geometry.centerOffset, 20.8, accuracy: 0.001)
        XCTAssertEqual(geometry.orbitRadius, geometry.radius * 0.85, accuracy: 0.001)

        let size = CGSize(width: geometry.visibleDepth, height: geometry.radius * 2)
        let selectedPoint = geometry.itemPoint(angle: .pi, in: size)
        XCTAssertEqual(selectedPoint.x, geometry.radius - geometry.orbitRadius, accuracy: 0.001)
        XCTAssertEqual(selectedPoint.y, geometry.radius, accuracy: 0.001)
        XCTAssertEqual(CircularDockItem.referenceItems.filter(\.isSelected).count, 1)

        let items = CircularDockItem.referenceItems
        XCTAssertEqual(items[0].angle - items[1].angle, CircularDockGeometry.itemStepAngle, accuracy: 0.001)
        XCTAssertEqual(items[1].angle - items[2].angle, CircularDockGeometry.itemStepAngle, accuracy: 0.001)

        let center = geometry.center(in: size)
        for item in CircularDockItem.referenceItems {
            let point = geometry.itemPoint(angle: item.angle, in: size)
            let distance = hypot(point.x - center.x, point.y - center.y)
            XCTAssertEqual(distance, geometry.orbitRadius, accuracy: 0.001)
        }
    }

    func testTransparentWindowCornersAreOutsideCircularHitRegion() {
        let geometry = CircularDockGeometry(screenHeight: 1050)
        let size = CGSize(width: geometry.visibleDepth, height: geometry.radius * 2)

        XCTAssertTrue(geometry.contains(CGPoint(x: 0, y: geometry.radius), in: size))
        XCTAssertFalse(geometry.contains(CGPoint(x: 0, y: 0), in: size))
        XCTAssertFalse(geometry.contains(CGPoint(x: geometry.visibleDepth / 2, y: 0), in: size))
        XCTAssertTrue(geometry.contains(CGPoint(x: geometry.visibleDepth, y: geometry.radius), in: size))
    }

    func testDockGeometryScalesWithScreenHeight() {
        let reference = CircularDockGeometry(screenHeight: 1050)
        let doubled = CircularDockGeometry(screenHeight: 2100)

        XCTAssertEqual(doubled.radius, reference.radius * 2, accuracy: 0.001)
        XCTAssertEqual(doubled.visibleDepth, reference.visibleDepth * 2, accuracy: 0.001)
        XCTAssertEqual(doubled.orbitRadius, reference.orbitRadius * 2, accuracy: 0.001)
    }

    func testLeadingAnchorPointUsesOrbitRadius() {
        let geometry = CircularDockGeometry(screenHeight: 1050)
        let size = CGSize(width: geometry.visibleDepth, height: geometry.radius * 2)

        for item in CircularDockItem.referenceItems {
            let leadingAnchor = geometry.itemPoint(angle: item.angle, in: size)
            let center = geometry.center(in: size)
            let distance = hypot(leadingAnchor.x - center.x, leadingAnchor.y - center.y)
            XCTAssertEqual(distance, geometry.orbitRadius, accuracy: 0.001)
        }
    }

    func testHoverDoesNotChangeDockStateOrSelection() {
        var dock = makeDock()
        present(&dock)
        let selection = dock.selectedItemID

        dock.handle(.hover("b"))

        XCTAssertEqual(dock.state, .dockIdle)
        XCTAssertEqual(dock.hoveredItemID, "b")
        XCTAssertEqual(dock.selectedItemID, selection)
        XCTAssertNil(dock.activeToolID)
    }

    func testScrollSnapsBeforeSelectionAndActivation() {
        var dock = makeDock()
        present(&dock)

        dock.handle(.scroll(delta: 1.6, displayedAngle: 0))
        XCTAssertEqual(dock.state, .browsing)
        XCTAssertNotEqual(dock.selectedItemID, "b")

        dock.handle(.confirm(displayedAngle: 1.6))
        XCTAssertEqual(dock.state, .snapping)
        XCTAssertEqual(dock.pendingActivationItemID, "b")
        dock.handle(.snapAnimationCompleted)

        XCTAssertEqual(dock.state, .toolActive)
        XCTAssertEqual(dock.activeToolID, "b")
    }

    func testDisabledClickDoesNotCreateActivationIntent() {
        var dock = DockInteraction(items: [
            DockSelectableItem(id: "a", angle: 0),
            DockSelectableItem(id: "b", angle: 1, isEnabled: false)
        ])
        present(&dock)
        let selection = dock.selectedItemID

        dock.handle(.click("b", displayedAngle: 0))

        XCTAssertEqual(dock.state, .dockIdle)
        XCTAssertEqual(dock.selectedItemID, selection)
        XCTAssertNil(dock.pendingActivationItemID)
        XCTAssertFalse(dock.isActivationAvailable)
    }

    func testSnappingPointerHoverDoesNotCancelButScrollDoes() {
        var dock = makeDock()
        present(&dock)
        dock.handle(.click("b", displayedAngle: 0, activateAfterSnap: true))
        XCTAssertEqual(dock.state, .snapping)

        dock.handle(.hover("c"))
        XCTAssertEqual(dock.state, .snapping)
        XCTAssertEqual(dock.pendingActivationItemID, "b")

        dock.handle(.scroll(delta: 0.2, displayedAngle: 0.5))
        XCTAssertEqual(dock.state, .browsing)
        XCTAssertNil(dock.pendingActivationItemID)
        XCTAssertNil(dock.snapTargetItemID)
    }

    func testGlobalToggleCancelsPendingActivationAndRestoresNearestAngle() {
        var dock = makeDock()
        present(&dock)
        dock.handle(.scroll(delta: 0.4, displayedAngle: 0))
        dock.handle(.click("b", displayedAngle: 0.4))
        dock.handle(.globalToggle(pointerInEdge: true, displayedAngle: 0.55))

        XCTAssertEqual(dock.state, .hiding)
        XCTAssertNil(dock.pendingActivationItemID)
        XCTAssertEqual(dock.preHidePresentationContext?.restorePolicy, .snapToNearestAtRestoredAngle)
        XCTAssertFalse(dock.edgeTriggerArmed)

        dock.handle(.hideAnimationCompleted)
        dock.handle(.pointerOutsideEdge)
        dock.handle(.edgeEntered)
        dock.handle(.edgeDwellElapsed)
        XCTAssertEqual(dock.appearanceReason, .visibilityReversal)
        dock.handle(.showAnimationCompleted)
        XCTAssertEqual(dock.state, .snapping)
        dock.handle(.snapAnimationCompleted)

        XCTAssertEqual(dock.state, .dockIdle)
        XCTAssertNil(dock.preHidePresentationContext)
    }

    func testEdgeTriggerRequiresLeavingAfterHide() {
        var dock = makeDock()
        present(&dock)
        dock.handle(.globalToggle(pointerInEdge: true, displayedAngle: 0))
        dock.handle(.hideAnimationCompleted)

        dock.handle(.edgeEntered)
        XCTAssertEqual(dock.state, .hidden)
        dock.handle(.pointerOutsideEdge)
        dock.handle(.edgeEntered)
        XCTAssertEqual(dock.state, .triggerPending)
        dock.handle(.edgeDwellElapsed)
        XCTAssertEqual(dock.state, .appearing)
    }

    func testToolReturnRestoresDockAndSelectedTool() {
        var dock = makeDock()
        present(&dock)
        dock.handle(.click("a", displayedAngle: 0))
        XCTAssertEqual(dock.state, .toolActive)
        XCTAssertEqual(dock.activeToolID, "a")

        dock.handle(.closeTool)
        XCTAssertEqual(dock.state, .appearing)
        XCTAssertEqual(dock.appearanceReason, .toolReturn)
        dock.handle(.showAnimationCompleted)

        XCTAssertEqual(dock.state, .dockIdle)
        XCTAssertEqual(dock.selectedItemID, "a")
        XCTAssertNil(dock.activeToolID)
    }

    func testAngleDeltaWrapsAcrossPiBoundary() {
        XCTAssertEqual(DockInteraction.shortestAngleDelta(from: .pi - 0.1, to: -.pi + 0.1), 0.2, accuracy: 0.0001)
        XCTAssertEqual(DockInteraction.shortestAngleDelta(from: -.pi + 0.1, to: .pi - 0.1), -0.2, accuracy: 0.0001)
    }

    func testUiExitDuringBrowsingStoresDisplayedAngleForNearestRestore() {
        var dock = makeDock()
        present(&dock)
        dock.handle(.scroll(delta: 0.6, displayedAngle: 0))
        dock.handle(.uiExit(displayedAngle: 0.42))

        XCTAssertEqual(dock.state, .hiding)
        XCTAssertEqual(dock.rotationAngle, 0.42, accuracy: 0.0001)
        XCTAssertEqual(dock.preHidePresentationContext?.rotationAngle ?? -1, 0.42, accuracy: 0.0001)
        XCTAssertEqual(dock.preHidePresentationContext?.restorePolicy, .snapToNearestAtRestoredAngle)
        XCTAssertNil(dock.candidateItemID)
        XCTAssertNil(dock.snapTargetItemID)
    }

    func testUiExitDuringSnappingCancelsPendingActivation() {
        var dock = makeDock()
        present(&dock)
        dock.handle(.click("b", displayedAngle: 0.4))
        dock.handle(.uiExit(displayedAngle: 0.22))

        XCTAssertEqual(dock.state, .hiding)
        XCTAssertEqual(dock.preHidePresentationContext?.restorePolicy, .snapToNearestAtRestoredAngle)
        XCTAssertEqual(dock.preHidePresentationContext?.rotationAngle ?? -1, 0.22, accuracy: 0.0001)
        XCTAssertNil(dock.pendingActivationItemID)
    }

    private func makeDock() -> DockInteraction {
        DockInteraction(items: [
            DockSelectableItem(id: "a", angle: 0),
            DockSelectableItem(id: "b", angle: 1.6),
            DockSelectableItem(id: "c", angle: 3.1)
        ])
    }

    private func present(_ dock: inout DockInteraction) {
        dock.handle(.globalToggle(pointerInEdge: false, displayedAngle: 0))
        dock.handle(.showAnimationCompleted)
    }
}
