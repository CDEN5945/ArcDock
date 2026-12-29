import Foundation

public enum DockInteractionState: Equatable {
    case hidden, triggerPending, appearing, dockIdle, browsing, snapping, hiding, toolActive
}

public enum DockPresentation: Equatable {
    case circularDock
    case toolUI(toolID: String, sessionID: String?)
}

public enum DockRestorePolicy: Equatable {
    case preserveSelection
    case snapToNearestAtRestoredAngle
}

public struct DockPresentationContext: Equatable {
    public let presentation: DockPresentation
    public let rotationAngle: Double
    public let selectedItemID: String?
    public let restorePolicy: DockRestorePolicy

    public init(presentation: DockPresentation, rotationAngle: Double, selectedItemID: String?, restorePolicy: DockRestorePolicy) {
        self.presentation = presentation
        self.rotationAngle = rotationAngle
        self.selectedItemID = selectedItemID
        self.restorePolicy = restorePolicy
    }
}

public enum DockAppearanceReason: Equatable {
    case initialPresentation, toolReturn, visibilityReversal
}

public struct DockSelectableItem: Equatable {
    public let id: String
    public let angle: Double
    public let isEnabled: Bool

    public init(id: String, angle: Double, isEnabled: Bool = true) {
        self.id = id
        self.angle = angle
        self.isEnabled = isEnabled
    }
}

public enum DockInput {
    case pointerOutsideEdge, edgeEntered, edgeExited, edgeDwellElapsed
    case hover(String?)
    case displayedAngleChanged(Double)
    case scroll(delta: Double, displayedAngle: Double)
    case scrollSettled
    case click(String, displayedAngle: Double, activateAfterSnap: Bool = false)
    case confirm(displayedAngle: Double)
    case showAnimationCompleted
    case hideAnimationCompleted
    case snapAnimationCompleted
    case globalToggle(pointerInEdge: Bool, displayedAngle: Double)
    case closeTool
    case uiExit(displayedAngle: Double)
}

/// Deterministic interaction reducer. UI animation drivers report completion through DockInput.
public struct DockInteraction {
    public private(set) var state: DockInteractionState = .hidden
    public private(set) var hoveredItemID: String?
    public private(set) var candidateItemID: String?
    public private(set) var selectedItemID: String?
    public private(set) var activeToolID: String?
    public private(set) var edgeTriggerArmed: Bool
    public private(set) var rotationAngle: Double = 0
    public private(set) var snapTargetItemID: String?
    public private(set) var pendingActivationItemID: String?
    public private(set) var preHidePresentationContext: DockPresentationContext?
    public private(set) var appearanceReason: DockAppearanceReason = .initialPresentation
    public private(set) var isActivationAvailable = true

    private let items: [DockSelectableItem]

    public init(items: [DockSelectableItem], pointerInEdge: Bool = false) {
        self.items = items
        self.edgeTriggerArmed = !pointerInEdge
        self.selectedItemID = items.first(where: \.isEnabled)?.id
    }

    public mutating func handle(_ input: DockInput) {
        switch input {
        case .pointerOutsideEdge:
            if state == .hidden || state == .hiding { edgeTriggerArmed = true }
        case .edgeEntered:
            guard state == .hidden, edgeTriggerArmed else { return }
            edgeTriggerArmed = false
            state = .triggerPending
        case .edgeExited:
            guard state == .triggerPending else { return }
            state = .hidden
            edgeTriggerArmed = true
        case .edgeDwellElapsed:
            guard state == .triggerPending else { return }
            beginAppearing()
        case .hover(let id):
            hoveredItemID = id
        case .displayedAngleChanged(let angle):
            rotationAngle = angle
        case .scroll(let delta, let displayedAngle):
            handleScroll(delta: delta, displayedAngle: displayedAngle)
        case .scrollSettled:
            guard state == .browsing else { return }
            startSnap(to: nearestEnabledItem(to: rotationAngle)?.id, activation: nil)
        case .click(let id, let displayedAngle, let activateAfterSnap):
            handleClick(id, displayedAngle: displayedAngle, activateAfterSnap: activateAfterSnap)
        case .confirm(let displayedAngle):
            handleConfirm(displayedAngle: displayedAngle)
        case .showAnimationCompleted:
            handleShowAnimationCompleted()
        case .hideAnimationCompleted:
            guard state == .hiding else { return }
            state = .hidden
        case .snapAnimationCompleted:
            handleSnapAnimationCompleted()
        case .globalToggle(let pointerInEdge, let displayedAngle):
            handleGlobalToggle(pointerInEdge: pointerInEdge, displayedAngle: displayedAngle)
        case .closeTool:
            guard state == .toolActive, let activeToolID else { return }
            selectedItemID = activeToolID
            self.activeToolID = nil
            appearanceReason = .toolReturn
            state = .appearing
        case .uiExit(let displayedAngle):
            handleUIExit(displayedAngle: displayedAngle)
        }
    }

    private var isBrowsingOrSnapping: Bool {
        state == .browsing || state == .snapping
    }

    private mutating func handleScroll(delta: Double, displayedAngle: Double) {
        guard state == .dockIdle || isBrowsingOrSnapping else { return }
        if state == .snapping { pendingActivationItemID = nil }
        rotationAngle = displayedAngle + delta
        candidateItemID = nearestEnabledItem(to: rotationAngle)?.id
        snapTargetItemID = nil
        state = .browsing
    }

    private mutating func handleClick(_ id: String, displayedAngle: Double, activateAfterSnap: Bool) {
        guard let item = item(id), item.isEnabled else {
            isActivationAvailable = false
            return
        }
        isActivationAvailable = true

        let highlightedItemID = isBrowsingOrSnapping
            ? candidateItemID ?? snapTargetItemID
            : selectedItemID
        let activation = id == highlightedItemID || activateAfterSnap ? id : nil

        switch state {
        case .dockIdle:
            guard id != highlightedItemID else {
                activate(id)
                return
            }
            rotationAngle = displayedAngle
            startSnap(to: id, activation: activateAfterSnap ? id : nil)
        case .browsing, .snapping:
            rotationAngle = displayedAngle
            startSnap(to: id, activation: activation)
        default:
            return
        }
    }

    private mutating func handleConfirm(displayedAngle: Double) {
        switch state {
        case .dockIdle:
            if let selectedItemID, item(selectedItemID)?.isEnabled == true {
                activate(selectedItemID)
            }
        case .browsing:
            guard let target = nearestEnabledItem(to: displayedAngle)?.id else { return }
            rotationAngle = displayedAngle
            startSnap(to: target, activation: target)
        case .snapping:
            guard let target = snapTargetItemID, item(target)?.isEnabled == true else { return }
            pendingActivationItemID = target
        default:
            return
        }
    }

    private mutating func handleShowAnimationCompleted() {
        guard state == .appearing else { return }

        switch appearanceReason {
        case .initialPresentation:
            state = .dockIdle
        case .toolReturn:
            state = .dockIdle
            consumeRestoreContext()
        case .visibilityReversal:
            restorePreHidePresentation()
        }
    }

    private mutating func restorePreHidePresentation() {
        guard let context = preHidePresentationContext else {
            state = .dockIdle
            return
        }

        switch context.presentation {
        case .circularDock:
            rotationAngle = context.rotationAngle
            selectedItemID = context.selectedItemID
            guard context.restorePolicy == .snapToNearestAtRestoredAngle else {
                state = .dockIdle
                consumeRestoreContext()
                return
            }
            startSnap(to: nearestEnabledItem(to: rotationAngle)?.id, activation: nil)
        case .toolUI(let toolID, _):
            guard item(toolID)?.isEnabled == true else {
                activeToolID = nil
                state = .dockIdle
                consumeRestoreContext()
                return
            }
            activeToolID = toolID
            state = .toolActive
            consumeRestoreContext()
        }
    }

    private mutating func handleSnapAnimationCompleted() {
        guard state == .snapping, let target = snapTargetItemID else { return }
        selectedItemID = target
        rotationAngle = angleForItem(target)
        snapTargetItemID = nil
        candidateItemID = nil

        if let activation = pendingActivationItemID,
           activation == target,
           item(activation)?.isEnabled == true {
            pendingActivationItemID = nil
            activate(activation)
            return
        }

        pendingActivationItemID = nil
        state = .dockIdle
        if appearanceReason == .visibilityReversal { consumeRestoreContext() }
    }

    private mutating func handleGlobalToggle(pointerInEdge: Bool, displayedAngle: Double) {
        switch state {
        case .hidden, .triggerPending, .hiding:
            beginAppearing()
        case .appearing:
            if appearanceReason == .toolReturn { recordDockContext() }
            beginHiding(pointerInEdge: pointerInEdge)
        case .dockIdle, .browsing, .snapping, .toolActive:
            recordPresentationBeforeHiding(displayedAngle: displayedAngle)
            beginHiding(pointerInEdge: pointerInEdge)
        }
    }

    private mutating func recordPresentationBeforeHiding(displayedAngle: Double) {
        switch state {
        case .dockIdle:
            recordDockContext()
        case .browsing, .snapping:
            rotationAngle = displayedAngle
            preHidePresentationContext = DockPresentationContext(
                presentation: .circularDock,
                rotationAngle: displayedAngle,
                selectedItemID: selectedItemID,
                restorePolicy: .snapToNearestAtRestoredAngle
            )
        case .toolActive:
            guard let activeToolID else { return }
            preHidePresentationContext = DockPresentationContext(
                presentation: .toolUI(toolID: activeToolID, sessionID: nil),
                rotationAngle: rotationAngle,
                selectedItemID: selectedItemID,
                restorePolicy: .preserveSelection
            )
        default:
            return
        }
    }

    private mutating func beginHiding(pointerInEdge: Bool) {
        state = .hiding
        edgeTriggerArmed = !pointerInEdge
        clearTransientInput()
    }

    private mutating func handleUIExit(displayedAngle: Double) {
        guard state == .dockIdle || isBrowsingOrSnapping else { return }
        rotationAngle = displayedAngle
        if isBrowsingOrSnapping {
            preHidePresentationContext = DockPresentationContext(
                presentation: .circularDock,
                rotationAngle: displayedAngle,
                selectedItemID: selectedItemID,
                restorePolicy: .snapToNearestAtRestoredAngle
            )
        } else {
            recordDockContext()
        }
        clearTransientInput()
        state = .hiding
    }

    public static func shortestAngleDelta(from previous: Double, to current: Double) -> Double {
        var delta = current - previous
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        return delta
    }

    private func item(_ id: String) -> DockSelectableItem? { items.first { $0.id == id } }
    private func angleForItem(_ id: String) -> Double { item(id)?.angle ?? rotationAngle }
    private func nearestEnabledItem(to angle: Double) -> DockSelectableItem? {
        items.filter(\.isEnabled).min {
            abs(Self.shortestAngleDelta(from: angle, to: $0.angle)) < abs(Self.shortestAngleDelta(from: angle, to: $1.angle))
        }
    }
    private mutating func startSnap(to id: String?, activation: String?) {
        guard let id else { return }
        snapTargetItemID = id
        candidateItemID = id
        pendingActivationItemID = activation
        state = .snapping
    }
    private mutating func activate(_ id: String) {
        guard item(id)?.isEnabled == true else { return }
        activeToolID = id
        state = .toolActive
    }
    private mutating func recordDockContext() {
        preHidePresentationContext = DockPresentationContext(presentation: .circularDock, rotationAngle: rotationAngle, selectedItemID: selectedItemID, restorePolicy: .preserveSelection)
    }
    private mutating func beginAppearing() {
        appearanceReason = preHidePresentationContext == nil ? .initialPresentation : .visibilityReversal
        state = .appearing
    }
    private mutating func clearTransientInput() {
        hoveredItemID = nil
        candidateItemID = nil
        snapTargetItemID = nil
        pendingActivationItemID = nil
    }
    private mutating func consumeRestoreContext() { preHidePresentationContext = nil }
}
