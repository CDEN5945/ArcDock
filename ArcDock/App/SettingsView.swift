import SwiftUI
import AppKit
import ServiceManagement

enum AppearanceSettings {
    static let modeKey = "appearanceMode"

    static func apply(_ mode: String) {
        switch mode {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }
}

enum ScreenshotPreviewSettings {
    static let heightKey = "screenshotPreviewHeight"
    static let minimumHeight = 300.0
    static let maximumHeight = 600.0
    static let defaultHeight = 400.0
    static let widthKey = "screenshotPreviewWidth"
    static let minimumWidth = 300.0
    static let maximumWidth = 900.0
    static let defaultWidth = 400.0
}

enum ClipboardPreviewSettings {
    static let heightKey = "clipboardPreviewHeight"
    static let minimumHeight = 300.0
    static let maximumHeight = 600.0
    static let defaultHeight = 300.0
    static let widthKey = "clipboardPreviewWidth"
    static let minimumWidth = 300.0
    static let maximumWidth = 900.0
    static let defaultWidth = 300.0
}

enum PixelRulerSettings {
    static let unitKey = "pixelRulerUnit"
    static let showsScaleKey = "pixelRulerShowsScale"
    static let defaultUnit = PixelRulerUnit.logicalPixels.rawValue
    static let defaultShowsScale = true
}

enum PixelRulerUnit: String {
    case logicalPixels
    case backingPixels

    var titleKey: String {
        switch self {
        case .logicalPixels: "Logical Pixels (pt)"
        case .backingPixels: "Backing Pixels (px)"
        }
    }

    var suffix: String {
        switch self {
        case .logicalPixels: "pt"
        case .backingPixels: "px"
        }
    }
}

enum ScrollSettings {
    static let sensitivityKey = "scrollSensitivity"
    static let reverseDirectionKey = "reverseRotationDirection"
    static let animationCurveKey = "rotationAnimationCurve"
    static let animationDurationKey = "rotationAnimationDuration"
    static let dockVisibilityAnimationDurationKey = "dockVisibilityAnimationDuration"
    static let activateClickedItemAfterSnapKey = "activateClickedItemAfterSnap"

    static let defaultAutoHideDelay = 0.8
    static let minimumAutoHideDelay = 0.0
    static let maximumAutoHideDelay = 5.0
    static let defaultSensitivity = 0.6
    static let minimumSensitivity = 0.1
    static let maximumSensitivity = 2.0
    static let defaultAnimationDuration = 0.13
    static let minimumAnimationDuration = 0.08
    static let maximumAnimationDuration = 0.5
    static let defaultDockVisibilityAnimationDuration = 0.28
    static let minimumDockVisibilityAnimationDuration = 0.1
    static let maximumDockVisibilityAnimationDuration = 0.8

    static func validatedSensitivity(_ value: Double) -> Double {
        value.isFinite
            ? min(max(value, minimumSensitivity), maximumSensitivity)
            : defaultSensitivity
    }

    static func validatedAnimationDuration(_ value: Double) -> Double {
        value.isFinite
            ? min(max(value, minimumAnimationDuration), maximumAnimationDuration)
            : defaultAnimationDuration
    }

    static func validatedDockVisibilityAnimationDuration(_ value: Double) -> Double {
        value.isFinite
            ? min(max(value, minimumDockVisibilityAnimationDuration), maximumDockVisibilityAnimationDuration)
            : defaultDockVisibilityAnimationDuration
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            sensitivityKey: defaultSensitivity,
            reverseDirectionKey: false,
            animationCurveKey: "easeInOut",
            animationDurationKey: defaultAnimationDuration,
            dockVisibilityAnimationDurationKey: defaultDockVisibilityAnimationDuration,
            activateClickedItemAfterSnapKey: false
        ])
    }
}

struct SettingsView: View {
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var selection: SettingsCategory? = .general
    @State private var isSidebarVisible = true

    var body: some View {
        HStack(spacing: 0) {
            if isSidebarVisible {
                HStack(spacing: 0) {
                    sidebar
                    Divider()
                }
                .transition(.move(edge: .leading))
            }
            detail
        }
        .id(language)
        .animation(.easeInOut(duration: 0.2), value: isSidebarVisible)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    isSidebarVisible.toggle()
                } label: {
                    Image(systemName: "sidebar.left")
                        .frame(width: 16, height: 16)
                }
                .help(isSidebarVisible ? L10n.tr("Hide Sidebar") : L10n.tr("Show Sidebar"))
                .accessibilityLabel(isSidebarVisible ? L10n.tr("Hide Sidebar") : L10n.tr("Show Sidebar"))
            }
        }
        .frame(minWidth: 760, minHeight: 460)
    }

    private var sidebar: some View {
        List(selection: $selection) {
            ForEach(SettingsCategory.allCases) { category in
                Label(category.title, systemImage: category.systemImage)
                    .tag(category)
            }
        }
        .listStyle(.sidebar)
        .frame(width: 200)
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .general:
            GeneralSettingsView()
        case .appearance:
            AppearanceSettingsView()
        case .tools:
            ToolSettingsView()
        case .keyboardShortcuts:
            Text(L10n.tr("No settings available yet."))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .scrollRotation:
            ScrollRotationSettingsView()
        case nil:
            Text(L10n.tr("Select a category."))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private enum SettingsCategory: String, CaseIterable, Identifiable {
    case general
    case appearance
    case scrollRotation
    case keyboardShortcuts
    case tools

    var id: Self { self }

    var title: String {
        switch self {
        case .general: L10n.tr("General")
        case .appearance: L10n.tr("Appearance")
        case .scrollRotation: L10n.tr("Scroll & Rotation")
        case .keyboardShortcuts: L10n.tr("Keyboard Shortcuts")
        case .tools: L10n.tr("Tools")
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "circle.lefthalf.filled"
        case .scrollRotation: "arrow.up.arrow.down"
        case .keyboardShortcuts: "keyboard"
        case .tools: "square.grid.2x2"
        }
    }
}

private struct GeneralSettingsView: View {
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @AppStorage(ScrollSettings.dockVisibilityAnimationDurationKey)
    private var animationDuration = ScrollSettings.defaultDockVisibilityAnimationDuration
    @AppStorage(ScrollSettings.activateClickedItemAfterSnapKey)
    private var activateClickedItemAfterSnap = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section(L10n.tr("Language")) {
                Picker(L10n.tr("Language"), selection: $language) {
                    Text(L10n.tr(AppLanguage.system.titleKey)).tag(AppLanguage.system.rawValue)
                    Text(L10n.tr(AppLanguage.english.titleKey)).tag(AppLanguage.english.rawValue)
                    Text(L10n.tr(AppLanguage.korean.titleKey)).tag(AppLanguage.korean.rawValue)
                }
                .pickerStyle(.segmented)
            }

            Section(L10n.tr("Tool Panel Interaction")) {
                Toggle(L10n.tr("Run an item when clicking to select it"), isOn: $activateClickedItemAfterSnap)
                LabeledContent(L10n.tr("Auto Hide Delay")) {
                    VStack(alignment: .trailing, spacing: 10) {
                        // Auto Hide Delay Setting
                    }
                }
            }

            Section(L10n.tr("Startup")) {
                Toggle(L10n.tr("Launch at login"), isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
            }

            Section(L10n.tr("Tool Panel Animation")) {
                LabeledContent(L10n.tr("Duration")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.format("%@ s", animationDuration.formatted(.number.precision(.fractionLength(2)))))
                            .foregroundStyle(.secondary)
                        Slider(
                            value: $animationDuration,
                            in: ScrollSettings.minimumDockVisibilityAnimationDuration...ScrollSettings.maximumDockVisibilityAnimationDuration
                        )
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .alert(L10n.tr("Could Not Update Login Item"), isPresented: Binding(
            get: { launchAtLoginError != nil },
            set: { if !$0 { launchAtLoginError = nil } }
        )) {
            Button(L10n.tr("OK"), role: .cancel) { launchAtLoginError = nil }
        } message: {
            Text(launchAtLoginError ?? "")
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = error.localizedDescription
        }
    }
}

private struct AppearanceSettingsView: View {
    @AppStorage(AppearanceSettings.modeKey) private var mode = "system"

    var body: some View {
        Form {
            Section(L10n.tr("Appearance")) {
                Picker(L10n.tr("Appearance"), selection: $mode) {
                    Text(L10n.tr("System Default")).tag("system")
                    Text(L10n.tr("Light")).tag("light")
                    Text(L10n.tr("Dark")).tag("dark")
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .onAppear { AppearanceSettings.apply(mode) }
        .onChange(of: mode) { AppearanceSettings.apply($0) }
    }
}

private struct ToolSettingsView: View {
    @AppStorage(ScreenshotPreviewSettings.heightKey)
    private var screenshotPreviewHeight = ScreenshotPreviewSettings.defaultHeight
    @AppStorage(ScreenshotPreviewSettings.widthKey)
    private var screenshotPreviewWidth = ScreenshotPreviewSettings.defaultWidth
    @AppStorage(ClipboardPreviewSettings.heightKey)
    private var clipboardPreviewHeight = ClipboardPreviewSettings.defaultHeight
    @AppStorage(ClipboardPreviewSettings.widthKey)
    private var clipboardPreviewWidth = ClipboardPreviewSettings.defaultWidth
    @AppStorage(PixelRulerSettings.unitKey)
    private var pixelRulerUnit = PixelRulerSettings.defaultUnit
    @AppStorage(PixelRulerSettings.showsScaleKey)
    private var pixelRulerShowsScale = PixelRulerSettings.defaultShowsScale

    var body: some View {
        Form {
            Section(L10n.tr("Screenshot")) {
                LabeledContent(L10n.tr("Preview Width")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.format("%@ pt", Int(screenshotPreviewWidth.rounded()).formatted()))
                            .foregroundStyle(.secondary)
                        Slider(
                            value: $screenshotPreviewWidth,
                            in: ScreenshotPreviewSettings.minimumWidth...ScreenshotPreviewSettings.maximumWidth,
                            step: 20
                        )
                    }
                }
                LabeledContent(L10n.tr("Preview Height")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.format("%@ pt", Int(screenshotPreviewHeight.rounded()).formatted()))
                            .foregroundStyle(.secondary)
                        Slider(
                            value: $screenshotPreviewHeight,
                            in: ScreenshotPreviewSettings.minimumHeight...ScreenshotPreviewSettings.maximumHeight,
                            step: 20
                        )
                    }
                }
            }
            Section(L10n.tr("Clipboard")) {
                LabeledContent(L10n.tr("Preview Width")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.format("%@ pt", Int(clipboardPreviewWidth.rounded()).formatted()))
                            .foregroundStyle(.secondary)
                        Slider(
                            value: $clipboardPreviewWidth,
                            in: ClipboardPreviewSettings.minimumWidth...ClipboardPreviewSettings.maximumWidth,
                            step: 20
                        )
                    }
                }
                LabeledContent(L10n.tr("Preview Height")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.format("%@ pt", Int(clipboardPreviewHeight.rounded()).formatted()))
                            .foregroundStyle(.secondary)
                        Slider(
                            value: $clipboardPreviewHeight,
                            in: ClipboardPreviewSettings.minimumHeight...ClipboardPreviewSettings.maximumHeight,
                            step: 20
                        )
                    }
                }
            }
            Section(L10n.tr("Pixel Ruler")) {
                Picker(L10n.tr("Measurement Unit"), selection: $pixelRulerUnit) {
                    ForEach([PixelRulerUnit.logicalPixels, .backingPixels], id: \.rawValue) { unit in
                        Text(L10n.tr(unit.titleKey)).tag(unit.rawValue)
                    }
                }
                Toggle(L10n.tr("Show Retina scale alongside measurement"), isOn: $pixelRulerShowsScale)
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }
}

private struct KeyboardShortcutsSettingsView: View {
    var body: some View {
        Form {
            Section(L10n.tr("Keyboard Shortcuts")) {
                // Keyboard Shortcuts Setting
            }
        }
    }
}

private struct ScrollRotationSettingsView: View {
    @AppStorage(ScrollSettings.sensitivityKey) private var sensitivity = ScrollSettings.defaultSensitivity
    @AppStorage(ScrollSettings.reverseDirectionKey) private var reverseDirection = false
    @AppStorage(ScrollSettings.animationCurveKey) private var animationCurve = "easeInOut"
    @AppStorage(ScrollSettings.animationDurationKey) private var animationDuration = ScrollSettings.defaultAnimationDuration

    var body: some View {
        Form {
            Section(L10n.tr("Scroll")) {
                LabeledContent(L10n.tr("Sensitivity")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(sensitivity.formatted(.number.precision(.fractionLength(1))))
                            .foregroundStyle(.secondary)
                        Slider(value: $sensitivity, in: ScrollSettings.minimumSensitivity...ScrollSettings.maximumSensitivity)
                    }
                }
                Toggle(L10n.tr("Reverse rotation direction"), isOn: $reverseDirection)
            }

            Section(L10n.tr("Rotation Animation")) {
                Picker(L10n.tr("Animation Curve"), selection: $animationCurve) {
                    Text(L10n.tr("Linear")).tag("linear")
                    Text(L10n.tr("Ease In-Out")).tag("easeInOut")
                    Text(L10n.tr("Spring")).tag("spring")
                }
                LabeledContent(L10n.tr("Duration")) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.format("%@ s", animationDuration.formatted(.number.precision(.fractionLength(2)))))
                            .foregroundStyle(.secondary)
                        Slider(value: $animationDuration, in: ScrollSettings.minimumAnimationDuration...ScrollSettings.maximumAnimationDuration)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }
}
