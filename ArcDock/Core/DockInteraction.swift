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
            guard state == .dockIdle || state == .browsing || state == .snapping else { return }
            if state == .snapping { pendingActivationItemID = nil }
            rotationAngle = displayedAngle + delta
            candidateItemID = nearestEnabledItem(to: rotationAngle)?.id
            snapTargetItemID = nil
            state = .browsing
        case .scrollSettled:
            guard state == .browsing else { return }
            startSnap(to: nearestEnabledItem(to: rotationAngle)?.id, activation: nil)
        case .click(let id, let displayedAngle, let activateAfterSnap):
            guard let item = item(id), item.isEnabled else { isActivationAvailable = false; return }
            isActivationAvailable = true
            let highlightedItemID = state == .browsing || state == .snapping
                ? candidateItemID ?? snapTargetItemID
                : selectedItemID
            let activation = id == highlightedItemID || activateAfterSnap ? id : nil
            switch state {
            case .dockIdle:
                if id == highlightedItemID { activate(id) }
                else {
                    rotationAngle = displayedAngle
                    startSnap(to: id, activation: activateAfterSnap ? id : nil)
                }
            case .browsing, .snapping:
                rotationAngle = displayedAngle
                startSnap(to: id, activation: activation)
            default: break
            }
        case .confirm(let displayedAngle):
            switch state {
            case .dockIdle:
                if let selectedItemID, item(selectedItemID)?.isEnabled == true { activate(selectedItemID) }
            case .browsing:
                let target = nearestEnabledItem(to: displayedAngle)?.id
                guard let target else { return }
                rotationAngle = displayedAngle
                startSnap(to: target, activation: target)
            case .snapping:
                guard let target = snapTargetItemID, item(target)?.isEnabled == true else { return }
                pendingActivationItemID = target
            default: break
            }
        case .showAnimationCompleted:
            guard state == .appearing else { return }
            if appearanceReason == .toolReturn {
                state = .dockIdle
                consumeRestoreContext()
            } else if appearanceReason == .visibilityReversal, let context = preHidePresentationContext {
                switch context.presentation {
                case .circularDock:
                    rotationAngle = context.rotationAngle
                    selectedItemID = context.selectedItemID
                    if context.restorePolicy == .snapToNearestAtRestoredAngle {
                        startSnap(to: nearestEnabledItem(to: rotationAngle)?.id, activation: nil)
                    } else { state = .dockIdle; consumeRestoreContext() }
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
            } else { state = .dockIdle }
        case .hideAnimationCompleted:
            guard state == .hiding else { return }
            state = .hidden
        case .snapAnimationCompleted:
            guard state == .snapping, let target = snapTargetItemID else { return }
            selectedItemID = target
            rotationAngle = angleForItem(target)
            snapTargetItemID = nil
            candidateItemID = nil
            if let activation = pendingActivationItemID, activation == target, item(activation)?.isEnabled == true {
                pendingActivationItemID = nil
                activate(activation)
            } else {
                pendingActivationItemID = nil
                state = .dockIdle
                if appearanceReason == .visibilityReversal { consumeRestoreContext() }
            }
        case .globalToggle(let pointerInEdge, let displayedAngle):
            switch state {
            case .hidden, .triggerPending: beginAppearing()
            case .hiding: beginAppearing()
            case .appearing:
                if appearanceReason == .toolReturn { recordDockContext() }
                state = .hiding
                edgeTriggerArmed = !pointerInEdge
                clearTransientInput()
            case .dockIdle, .browsing, .snapping, .toolActive:
                if state == .dockIdle { recordDockContext() }
                else if state == .browsing || state == .snapping {
                    rotationAngle = displayedAngle
                    preHidePresentationContext = DockPresentationContext(presentation: .circularDock, rotationAngle: displayedAngle, selectedItemID: selectedItemID, restorePolicy: .snapToNearestAtRestoredAngle)
                } else if let activeToolID {
                    preHidePresentationContext = DockPresentationContext(presentation: .toolUI(toolID: activeToolID, sessionID: nil), rotationAngle: rotationAngle, selectedItemID: selectedItemID, restorePolicy: .preserveSelection)
                }
                state = .hiding
                edgeTriggerArmed = !pointerInEdge
                clearTransientInput()
            }
        case .closeTool:
            guard state == .toolActive, let activeToolID else { return }
            selectedItemID = activeToolID
            self.activeToolID = nil
            appearanceReason = .toolReturn
            state = .appearing
        case .uiExit(let displayedAngle):
            guard state == .dockIdle || state == .browsing || state == .snapping else { return }
            rotationAngle = displayedAngle
            if state == .browsing || state == .snapping {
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
