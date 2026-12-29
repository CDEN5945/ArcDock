import AppKit
import Foundation
import SwiftUI
import ArcDockCore

@MainActor
final class DockScrollModel: ObservableObject {
    static let preciseRadiansPerPoint = CircularDockGeometry.itemStepAngle / 120
    static let wheelRadiansPerDelta = CircularDockGeometry.itemStepAngle / 4
    static let rotationDirection = -1.0
    static let settleDelay: TimeInterval = 0.14
    static let wheelSettleDelay: TimeInterval = 0.1
    static let wheelAnimationDuration: TimeInterval = 0.08

    @Published private(set) var rotationAngle = 0.0
    @Published private(set) var interactionState: DockInteractionState = .hidden
    @Published private(set) var selectedItemID: String?
    @Published private(set) var activeToolID: String?
    @Published private(set) var isSnapping = false

    private var items = ToolRegistry.dockItems
    private var toolOrderObserver: NSObjectProtocol?
    private var interaction: DockInteraction
    private var wheelAnimationVelocity = 0.0
    private var settleWorkItem: DispatchWorkItem?
    private var animationTask: Task<Void, Never>?
    private var settleGeneration = 0
    private var animationGeneration = 0
    private var reduceMotion = false

    var edgeTriggerArmed: Bool { interaction.edgeTriggerArmed }
    var highlightedItemID: String? {
        interaction.state == .browsing || interaction.state == .snapping
            ? interaction.candidateItemID ?? interaction.snapTargetItemID
            : interaction.selectedItemID
    }

    init(pointerInEdge: Bool = false) {
        interaction = DockInteraction(items: ToolRegistry.dockItems.map {
            DockSelectableItem(id: $0.id, angle: .pi - $0.angle)
        }, pointerInEdge: pointerInEdge)
        toolOrderObserver = NotificationCenter.default.addObserver(
            forName: ToolRegistry.orderDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadToolOrder() }
        }
        publishInteraction()
    }

    private func reloadToolOrder() {
        cancelMotion()
        items = ToolRegistry.dockItems
        interaction = DockInteraction(items: items.map {
            DockSelectableItem(id: $0.id, angle: .pi - $0.angle)
        })
        rotationAngle = 0
        publishInteraction()
    }

    func handleScrollWheel(_ event: NSEvent) {
        guard interaction.state == .dockIdle || interaction.state == .browsing || interaction.state == .snapping else { return }
        let rawDelta = Double(event.scrollingDeltaY)
        guard rawDelta.isFinite else { return }
        guard rawDelta != 0 else { return }

        let inheritedWheelVelocity = wheelAnimationVelocity
        let displayedAngle = rotationAngle
        settleWorkItem?.cancel()
        settleWorkItem = nil
        settleGeneration += 1
        animationTask?.cancel()
        animationTask = nil
        animationGeneration += 1
        let sensitivity = event.hasPreciseScrollingDeltas
            ? Self.preciseRadiansPerPoint
            : Self.wheelRadiansPerDelta
        let storedSensitivity = UserDefaults.standard.double(forKey: ScrollSettings.sensitivityKey)
        let sensitivityMultiplier = ScrollSettings.validatedSensitivity(storedSensitivity)
        let reverseDirection = UserDefaults.standard.bool(forKey: ScrollSettings.reverseDirectionKey)
        let direction = Self.rotationDirection * (reverseDirection ? -1 : 1)
        let angleDelta = direction * sensitivity * sensitivityMultiplier * rawDelta
        interaction.handle(.scroll(delta: angleDelta, displayedAngle: displayedAngle))
        let targetAngle = interaction.rotationAngle

        if event.hasPreciseScrollingDeltas {
            wheelAnimationVelocity = 0
            setDisplayedAngle(targetAngle)
        } else {
            setDisplayedAngle(displayedAngle)
            animate(
                to: targetAngle,
                duration: Self.wheelAnimationDuration,
                snapping: false,
                initialVelocity: inheritedWheelVelocity
            )
        }

        publishInteraction()
        let settleDelay = event.hasPreciseScrollingDeltas ? Self.settleDelay : Self.wheelSettleDelay
        scheduleSnap(after: settleDelay)
    }

    func cancelMotion() {
        settleGeneration += 1
        settleWorkItem?.cancel()
        settleWorkItem = nil
        animationGeneration += 1
        animationTask?.cancel()
        animationTask = nil
        wheelAnimationVelocity = 0
        isSnapping = false
    }

    func setReduceMotion(_ reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        guard reduceMotion else { return }
        if isSnapping, let target = interaction.snapTargetItemID,
           let item = items.first(where: { $0.id == target }) {
            cancelMotion()
            setDisplayedAngle(.pi - item.angle)
            interaction.handle(.snapAnimationCompleted)
            publishInteraction()
        } else {
            cancelMotion()
        }
    }

    func edgeEntered() -> Bool {
        guard interaction.state == .hidden, interaction.edgeTriggerArmed else { return false }
        interaction.handle(.edgeEntered)
        interaction.handle(.edgeDwellElapsed)
        interaction.handle(.showAnimationCompleted)
        publishInteraction()
        continueRestoredSnapIfNeeded()
        return true
    }

    func present() {
        interaction.handle(.globalToggle(pointerInEdge: false, displayedAngle: rotationAngle))
        interaction.handle(.showAnimationCompleted)
        publishInteraction()
        continueRestoredSnapIfNeeded()
    }

    func hide(pointerInEdge: Bool) {
        cancelMotion()
        interaction.handle(.globalToggle(pointerInEdge: pointerInEdge, displayedAngle: rotationAngle))
        if interaction.state == .hiding { interaction.handle(.hideAnimationCompleted) }
        publishInteraction()
    }

    func pointerOutsideEdge() {
        interaction.handle(.pointerOutsideEdge)
        publishInteraction()
    }

    func hover(_ itemID: String?) {
        interaction.handle(.hover(itemID))
        publishInteraction()
    }

    func click(_ itemID: String) {
        cancelScheduledMotion()
        interaction.handle(.click(
            itemID,
            displayedAngle: rotationAngle,
            activateAfterSnap: UserDefaults.standard.bool(forKey: ScrollSettings.activateClickedItemAfterSnapKey)
        ))
        publishInteraction()
        continueSnapIfNeeded()
    }

    func closeTool() {
        interaction.handle(.closeTool)
        interaction.handle(.showAnimationCompleted)
        publishInteraction()
    }

    func pointerExitedDock() {
        guard interaction.state == .dockIdle || interaction.state == .browsing || interaction.state == .snapping else { return }
        cancelMotion()
        interaction.handle(.uiExit(displayedAngle: rotationAngle))
        if interaction.state == .hiding { interaction.handle(.hideAnimationCompleted) }
        publishInteraction()
    }

    private func scheduleSnap(after delay: TimeInterval) {
        settleWorkItem?.cancel()
        settleGeneration += 1
        let scheduledGeneration = settleGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.settleGeneration == scheduledGeneration else { return }
            self.startSnap()
        }
        settleWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelScheduledMotion() {
        settleGeneration += 1
        settleWorkItem?.cancel()
        settleWorkItem = nil
        animationGeneration += 1
        animationTask?.cancel()
        animationTask = nil
        wheelAnimationVelocity = 0
    }

    private func startSnap() {
        interaction.handle(.scrollSettled)
        guard let itemID = interaction.snapTargetItemID,
              let item = items.first(where: { $0.id == itemID }) else { return }
        publishInteraction()
        let unwrappedTarget = .pi - item.angle
        let turns = ((rotationAngle - unwrappedTarget) / (2 * .pi)).rounded()
        let target = unwrappedTarget + turns * 2 * .pi
        settleWorkItem = nil
        let storedDuration = UserDefaults.standard.double(forKey: ScrollSettings.animationDurationKey)
        let duration = ScrollSettings.validatedAnimationDuration(storedDuration)
        animate(to: target, duration: duration, snapping: true)
    }

    private func animate(
        to target: Double,
        duration: TimeInterval,
        snapping: Bool,
        initialVelocity: Double = 0
    ) {
        if reduceMotion || duration <= 0 {
            animationTask?.cancel()
            animationTask = nil
            animationGeneration += 1
            wheelAnimationVelocity = 0
            rotationAngle = target
            interaction.handle(.displayedAngleChanged(target))
            if snapping { interaction.handle(.snapAnimationCompleted) }
            publishInteraction()
            return
        }
        animationTask?.cancel()
        animationGeneration += 1
        let currentAnimationGeneration = animationGeneration
        let start = rotationAngle
        let distance = target - start
        let startTime = ProcessInfo.processInfo.systemUptime
        let velocityLimit = duration > 0 ? abs(distance) * 2 / duration : 0
        let startVelocity = min(max(initialVelocity, -velocityLimit), velocityLimit)
        let animationCurve = UserDefaults.standard.string(forKey: ScrollSettings.animationCurveKey) ?? "easeInOut"
        isSnapping = snapping

        animationTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.animationGeneration == currentAnimationGeneration else { return }
                let progress = min(1, (ProcessInfo.processInfo.systemUptime - startTime) / duration)
                self.rotationAngle = self.interpolatedAngle(
                    from: start,
                    to: target,
                    progress: progress,
                    duration: duration,
                    initialVelocity: startVelocity,
                    snapping: snapping,
                    curve: animationCurve
                )
                self.interaction.handle(.displayedAngleChanged(self.rotationAngle))
                let t2 = progress * progress
                self.wheelAnimationVelocity = progress < 1
                    ? ((6 * t2 - 6 * progress) * start
                        + (3 * t2 - 4 * progress + 1) * duration * startVelocity
                        + (-6 * t2 + 6 * progress) * target) / duration
                    : 0
                if progress >= 1 {
                    self.rotationAngle = target
                    self.isSnapping = false
                    if snapping { self.interaction.handle(.snapAnimationCompleted) }
                    self.publishInteraction()
                    self.animationTask = nil
                    return
                }
                do {
                    try await Task.sleep(nanoseconds: 16_000_000)
                } catch {
                    return
                }
            }
        }
    }

    private func setDisplayedAngle(_ angle: Double) {
        rotationAngle = angle
        interaction.handle(.displayedAngleChanged(angle))
        publishInteraction()
    }

    private func publishInteraction() {
        interactionState = interaction.state
        selectedItemID = interaction.selectedItemID
        activeToolID = interaction.activeToolID
        isSnapping = interaction.state == .snapping
        rotationAngle = interaction.rotationAngle
    }

    private func continueSnapIfNeeded() {
        guard interaction.state == .snapping, let itemID = interaction.snapTargetItemID,
              let item = items.first(where: { $0.id == itemID }) else { return }
        let targetAngle = .pi - item.angle
        let turns = ((rotationAngle - targetAngle) / (2 * .pi)).rounded()
        let durationValue = UserDefaults.standard.double(forKey: ScrollSettings.animationDurationKey)
        animate(to: targetAngle + turns * 2 * .pi, duration: ScrollSettings.validatedAnimationDuration(durationValue), snapping: true)
    }

    private func continueRestoredSnapIfNeeded() {
        continueSnapIfNeeded()
    }

    private func interpolatedAngle(
        from start: Double,
        to target: Double,
        progress: Double,
        duration: TimeInterval,
        initialVelocity: Double,
        snapping: Bool,
        curve: String
    ) -> Double {
        let distance = target - start
        if snapping {
            let progressSquared = progress * progress
            let easedProgress: Double
            switch curve {
            case "linear":
                easedProgress = progress
            case "spring":
                let spring = 1 - exp(-7 * progress) * (cos(10 * progress) + 0.7 * sin(10 * progress))
                let springAtEnd = 1 - exp(-7) * (cos(10) + 0.7 * sin(10))
                easedProgress = spring / springAtEnd
            default:
                easedProgress = 3 * progressSquared - 2 * progressSquared * progress
            }
            return start + distance * easedProgress
        }

        let progressSquared = progress * progress
        let progressCubed = progressSquared * progress
        let startWeight = 2 * progressCubed - 3 * progressSquared + 1
        let velocityWeight = progressCubed - 2 * progressSquared + progress
        let targetWeight = -2 * progressCubed + 3 * progressSquared
        return startWeight * start + velocityWeight * duration * initialVelocity + targetWeight * target
    }
}
