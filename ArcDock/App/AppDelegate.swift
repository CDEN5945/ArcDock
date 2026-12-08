import AppKit
import Carbon
import ArcDockCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var edgeMonitor: Any?
    private var localMouseMonitor: Any?
    private var localScrollMonitor: Any?
    private var globalScrollMonitor: Any?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var panel: NSPanel?
    private var settingsWindow: NSWindow?
    private var dockScrollModel: DockScrollModel?
    private let dockAutoHideDelay: TimeInterval = 0.0
    private var autoHideWorkItem: DispatchWorkItem?
    private var autoHideGeneration = 0
    private var visibilityAnimationGeneration = 0
    private var isShowingPanel = false
    private var defaultsObserver: NSObjectProtocol?
    private var displayOptionsObserver: NSObjectProtocol?
    private var observedLanguage: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        ScrollSettings.registerDefaults()
        LanguageSettings.registerDefaults()
        UserDefaults.standard.register(defaults: [
            AppearanceSettings.modeKey: "system",
            ScreenshotPreviewSettings.heightKey: ScreenshotPreviewSettings.defaultHeight,
            ScreenshotPreviewSettings.widthKey: ScreenshotPreviewSettings.defaultWidth,
            ClipboardPreviewSettings.heightKey: ClipboardPreviewSettings.defaultHeight,
            ClipboardPreviewSettings.widthKey: ClipboardPreviewSettings.defaultWidth,
            PixelRulerSettings.unitKey: PixelRulerSettings.defaultUnit,
            PixelRulerSettings.showsScaleKey: PixelRulerSettings.defaultShowsScale
        ])
        AppearanceSettings.apply(UserDefaults.standard.string(forKey: AppearanceSettings.modeKey) ?? "system")
        observedLanguage = LanguageSettings.current.rawValue
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                AppearanceSettings.apply(UserDefaults.standard.string(forKey: AppearanceSettings.modeKey) ?? "system")
                guard let self else { return }
                let language = LanguageSettings.current.rawValue
                guard language != self.observedLanguage else { return }
                self.observedLanguage = language
                self.refreshLocalizedUI()
            }
        }
        displayOptionsObserver = NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dockScrollModel?.setReduceMotion(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
                if let self, let dockScrollModel = self.dockScrollModel,
                   let screen = self.panel?.screen ?? self.screenAtPointer() {
                    (self.panel?.contentView as? CircularDockHostingView)?.rootView = self.makeContentView(
                        geometry: CircularDockGeometry(screenHeight: screen.frame.height),
                        scrollModel: dockScrollModel
                    )
                }
            }
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenConfigurationChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        let pointerInEdge = screenAtPointer().map { screen in NSEvent.mouseLocation.x >= screen.frame.maxX - 2 } ?? false
        dockScrollModel = DockScrollModel(pointerInEdge: pointerInEdge)
        NSApp.setActivationPolicy(.accessory)
        installMenuBarItem()
        installEventMonitors()
        NSLog("ArcDock launched")
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        if let displayOptionsObserver { NotificationCenter.default.removeObserver(displayOptionsObserver) }
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
        removeEventMonitors()
        cancelAutoHide()
        dockScrollModel?.cancelMotion()
        NSLog("ArcDock terminated")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let alert = NSAlert()
        alert.messageText = L10n.tr("Quit ArcDock?")
        alert.informativeText = L10n.tr("ArcDock will stop running, and you won’t be able to use its tools.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.tr("Quit"))
        alert.addButton(withTitle: L10n.tr("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    private func refreshLocalizedUI() {
        installMenuBarItem()
        settingsWindow?.title = L10n.tr("ArcDock Settings")
    }

    private func installMenuBarItem() {
        let item: NSStatusItem
        if let statusItem {
            item = statusItem
        } else {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            statusItem = item
        }
        item.button?.image = NSImage(systemSymbolName: "circle.circle", accessibilityDescription: "ArcDock")

        let menu = NSMenu()
        menu.addItem(withTitle: L10n.tr("Show Tool Panel"), action: #selector(showPanel), keyEquivalent: "")
        menu.addItem(withTitle: L10n.tr("Settings"), action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.tr("Quit ArcDock"), action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        item.menu = menu
    }

    private func installEventMonitors() {
        edgeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in self?.handleMouseMovement() }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            DispatchQueue.main.async { [weak self] in self?.handleMouseMovement() }
            return event
        }
        localScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let shouldRoute = MainActor.assumeIsolated { [weak self] in
                guard let self, self.dockScrollModel?.activeToolID == nil else { return false }
                return self.pointerIsInsideDock()
            }
            guard shouldRoute else { return event }
            DispatchQueue.main.async { [weak self] in
                self?.dockScrollModel?.handleScrollWheel(event)
            }
            return nil
        }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.dockScrollModel?.activeToolID == nil,
                      self.pointerIsInsideDock() else { return }
                self.dockScrollModel?.handleScrollWheel(event)
            }
        }
        registerGlobalHotKey()
    }

    private func registerGlobalHotKey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let appDelegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { appDelegate.togglePanel() }
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &hotKeyHandler)

        let identifier = EventHotKeyID(signature: OSType(0x4152444B), id: 1)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey | optionKey), identifier, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    private func removeEventMonitors() {
        if let edgeMonitor { NSEvent.removeMonitor(edgeMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let localScrollMonitor { NSEvent.removeMonitor(localScrollMonitor) }
        if let globalScrollMonitor { NSEvent.removeMonitor(globalScrollMonitor) }
        edgeMonitor = nil
        localMouseMonitor = nil
        localScrollMonitor = nil
        globalScrollMonitor = nil
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
        hotKeyRef = nil
        hotKeyHandler = nil
    }

    @MainActor private func handleMouseMovement() {
        if pointerIsInsideDock() {
            cancelAutoHide()
        } else {
            scheduleAutoHide()
        }

        let location = NSEvent.mouseLocation
        guard let screen = screenAtPointer() else { return }
        let edge = screen.frame.maxX

        if location.x < edge - 12 {
            dockScrollModel?.pointerOutsideEdge()
        } else if location.x >= edge - 2 && location.y >= screen.frame.minY && location.y <= screen.frame.maxY {
            guard dockScrollModel?.edgeEntered() == true else { return }
            DispatchQueue.main.async { [weak self] in self?.showPanelIfNeeded() }
        }
    }

    @MainActor private func scheduleAutoHide() {
        guard !isShowingPanel,
              panel?.isVisible == true,
              (dockScrollModel?.interactionState == .dockIdle
                || dockScrollModel?.interactionState == .browsing
                || dockScrollModel?.interactionState == .snapping),
              autoHideWorkItem == nil else { return }
        autoHideGeneration += 1
        let generation = autoHideGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self,
                  self.autoHideGeneration == generation,
                  self.panel?.isVisible == true,
                  !self.pointerIsInsideDock() else { return }
            self.autoHideWorkItem = nil
            self.dockScrollModel?.pointerExitedDock()
            self.hidePanelWithAnimation()
        }
        autoHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + dockAutoHideDelay, execute: work)
    }

    @MainActor private func cancelAutoHide() {
        autoHideGeneration += 1
        autoHideWorkItem?.cancel()
        autoHideWorkItem = nil
    }

    @MainActor private func pointerIsInsideDock() -> Bool {
        guard let panel, panel.isVisible,
              let host = panel.contentView as? CircularDockHostingView else { return false }
        let location = NSEvent.mouseLocation
        let localPoint = CGPoint(x: location.x - panel.frame.minX, y: location.y - panel.frame.minY)
        return host.rootView.geometry.contains(localPoint, in: host.bounds.size)
    }

    @MainActor private func pointerIsInEdgeCallout() -> Bool {
        guard let screen = screenAtPointer() else { return false }
        let location = NSEvent.mouseLocation
        return location.x >= screen.frame.maxX - 2
            && location.y >= screen.frame.minY
            && location.y <= screen.frame.maxY
    }

    @MainActor @objc private func showPanel() {
        showPanelIfNeeded()
    }

    @MainActor private func showPanelIfNeeded() {
        cancelAutoHide()
        guard let screen = screenAtPointer() else { return }
        let geometry = CircularDockGeometry(screenHeight: screen.frame.height)

        if panel == nil {
            guard let dockScrollModel else { return }
            let initialSize = dockScrollModel.activeToolID == nil
                ? NSSize(width: geometry.visibleDepth, height: geometry.radius * 2)
                : toolPanelSize(for: dockScrollModel.activeToolID)
            let panel = NSPanel(
                contentRect: NSRect(origin: .zero, size: initialSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.isFloatingPanel = true
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.acceptsMouseMovedEvents = true
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.contentView = CircularDockHostingView(rootView: makeContentView(geometry: geometry, scrollModel: dockScrollModel))
            self.panel = panel
        }

        guard let panel, let dockScrollModel else { return }
        if dockScrollModel.interactionState == .hidden || dockScrollModel.interactionState == .hiding {
            dockScrollModel.present()
        }
        let panelSize = dockScrollModel.activeToolID == nil
            ? NSSize(width: geometry.visibleDepth, height: geometry.radius * 2)
            : toolPanelSize(for: dockScrollModel.activeToolID)
        panel.setContentSize(panelSize)
        (panel.contentView as? CircularDockHostingView)?.rootView = makeContentView(geometry: geometry, scrollModel: dockScrollModel)
        let targetOrigin = NSPoint(x: screen.frame.maxX - panelSize.width, y: screen.frame.midY - panelSize.height / 2)
        let wasVisible = panel.isVisible
        guard let host = panel.contentView as? CircularDockHostingView else { return }
        isShowingPanel = true
        visibilityAnimationGeneration += 1
        let generation = visibilityAnimationGeneration
        let currentTransform = host.layer?.presentation()?.transform
        host.wantsLayer = true
        guard let layer = host.layer else { return }
        layer.removeAnimation(forKey: "dockVisibility")
        let startTransform = wasVisible ? (currentTransform ?? layer.transform) : CATransform3DMakeTranslation(geometry.visibleDepth, 0, 0)
        layer.transform = CATransform3DIdentity
        panel.setFrameOrigin(targetOrigin)
        panel.orderFrontRegardless()
        animateDockLayer(layer, from: startTransform, to: CATransform3DIdentity, generation: generation) { [weak self] in
            self?.isShowingPanel = false
        }
    }

    private func makeContentView(geometry: CircularDockGeometry, scrollModel: DockScrollModel) -> ContentView {
        ContentView(geometry: geometry, scrollModel: scrollModel) { [weak self] isToolActive in
            self?.resizePanel(forTool: isToolActive)
        } onToolUIVisibilityChange: { [weak self] isVisible in
            self?.setToolUIVisible(isVisible)
        } onToolPreviewChange: { [weak self] isVisible in
            self?.resizePanelForToolPreview(isVisible)
        }
    }

    @MainActor private func resizePanelForToolPreview(_ isVisible: Bool) {
        guard let panel, let screen = panel.screen ?? screenAtPointer(),
              let toolID = dockScrollModel?.activeToolID,
              toolID == "2" || toolID == "3" else { return }
        let size: NSSize
        if toolID == "2" {
            let previewHeight = UserDefaults.standard.double(forKey: ScreenshotPreviewSettings.heightKey)
            let previewWidth = UserDefaults.standard.double(forKey: ScreenshotPreviewSettings.widthKey)
            size = NSSize(width: previewWidth, height: isVisible ? previewHeight + 250 : 300)
        } else {
            let previewHeight = UserDefaults.standard.double(forKey: ClipboardPreviewSettings.heightKey)
            let previewWidth = UserDefaults.standard.double(forKey: ClipboardPreviewSettings.widthKey)
            size = NSSize(width: previewWidth, height: isVisible ? previewHeight + 100 : 300)
        }
        panel.setFrame(
            NSRect(origin: NSPoint(x: screen.frame.maxX - size.width, y: screen.frame.midY - size.height / 2), size: size),
            display: true,
            animate: false
        )
    }

    @MainActor private func setToolUIVisible(_ isVisible: Bool) {
        guard let panel else { return }
        if isVisible {
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }

    @MainActor private func resizePanel(forTool isToolActive: Bool) {
        guard let panel, let screen = panel.screen ?? screenAtPointer() else { return }
        let geometry = CircularDockGeometry(screenHeight: screen.frame.height)
        let size = isToolActive
            ? toolPanelSize(for: dockScrollModel?.activeToolID)
            : NSSize(width: geometry.visibleDepth, height: geometry.radius * 2)
        let origin = NSPoint(x: screen.frame.maxX - size.width, y: screen.frame.midY - size.height / 2)
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: false)
    }

    private func toolPanelSize(for toolID: String?) -> NSSize {
        let width: Double
        if toolID == "2" {
            width = UserDefaults.standard.double(forKey: ScreenshotPreviewSettings.widthKey)
        } else if toolID == "3" {
            width = UserDefaults.standard.double(forKey: ClipboardPreviewSettings.widthKey)
        } else {
            width = 380
        }
        return NSSize(width: width, height: 300)
    }

    private func screenAtPointer() -> NSScreen? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(location) }) ?? NSScreen.main
    }

    @objc private func screenConfigurationChanged() {
        guard let panel, let screen = panel.screen ?? screenAtPointer() else { return }
        let geometry = CircularDockGeometry(screenHeight: screen.frame.height)
        let size = dockScrollModel?.activeToolID == nil
            ? NSSize(width: geometry.visibleDepth, height: geometry.radius * 2)
            : toolPanelSize(for: dockScrollModel?.activeToolID)
        if let dockScrollModel {
            (panel.contentView as? CircularDockHostingView)?.rootView = makeContentView(geometry: geometry, scrollModel: dockScrollModel)
        }
        panel.setFrame(NSRect(
            x: screen.frame.maxX - size.width,
            y: screen.frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        ), display: true)
    }

    @MainActor @objc private func togglePanel() {
        guard let panel, panel.isVisible else {
            showPanelIfNeeded()
            return
        }
        cancelAutoHide()
        dockScrollModel?.hide(pointerInEdge: pointerIsInEdgeCallout())
        hidePanelWithAnimation()
    }

    @MainActor private func hidePanelWithAnimation() {
        guard let panel, panel.isVisible,
              let host = panel.contentView as? CircularDockHostingView else { return }
        isShowingPanel = false
        visibilityAnimationGeneration += 1
        let generation = visibilityAnimationGeneration
        host.wantsLayer = true
        guard let layer = host.layer else { return }
        let startTransform = layer.presentation()?.transform ?? layer.transform
        let targetTransform = CATransform3DMakeTranslation(host.bounds.width, 0, 0)
        layer.removeAnimation(forKey: "dockVisibility")
        layer.transform = targetTransform
        animateDockLayer(layer, from: startTransform, to: targetTransform, generation: generation) { [weak self, weak panel, weak layer] in
            guard let self, let panel, let layer, self.visibilityAnimationGeneration == generation else { return }
            layer.removeAnimation(forKey: "dockVisibility")
            layer.transform = CATransform3DIdentity
            panel.orderOut(nil)
        }
    }

    @MainActor private func animateDockLayer(
        _ layer: CALayer,
        from startTransform: CATransform3D,
        to targetTransform: CATransform3D,
        generation: Int,
        completion: @escaping () -> Void
    ) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            layer.removeAnimation(forKey: "dockVisibility")
            layer.transform = targetTransform
            completion()
            return
        }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = startTransform
        animation.toValue = targetTransform
        animation.duration = ScrollSettings.validatedDockVisibilityAnimationDuration(
            UserDefaults.standard.double(forKey: ScrollSettings.dockVisibilityAnimationDurationKey)
        )
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.visibilityAnimationGeneration == generation else { return }
                completion()
            }
        }
        layer.add(animation, forKey: "dockVisibility")
        CATransaction.commit()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @MainActor @objc private func showSettings() {
        if let settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 360),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.tr("ArcDock Settings")
        window.toolbarStyle = .expanded
        window.contentViewController = NSHostingController(rootView: SettingsView())
        window.isReleasedWhenClosed = false
        window.center()
        settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
