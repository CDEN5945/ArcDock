import AppKit
import SwiftUI

@MainActor
private final class ScreenAwakeService: ObservableObject {
    static let shared = ScreenAwakeService()

    @Published var isOn: Bool {
        didSet {
            UserDefaults.standard.set(isOn, forKey: Self.isOnKey)
            updateActivity()
        }
    }

    private static let isOnKey = "screenAwakeIsOn"
    private var activity: NSObjectProtocol?

    private init() {
        isOn = UserDefaults.standard.bool(forKey: Self.isOnKey)
        updateActivity()
    }

    private func updateActivity() {
        if isOn {
            guard activity == nil else { return }
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled],
                reason: L10n.tr("Keep the screen awake")
            )
        } else if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
}

struct ScreenAwakeView: View {
    let context: ToolContext
    @ObservedObject private var service = ScreenAwakeService.shared

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text(L10n.tr("Screen Awake"))
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Screen Awake"))
            }

            Picker(L10n.tr("Screen Awake"), selection: $service.isOn) {
                Text(L10n.tr("Off")).tag(false)
                Text(L10n.tr("On")).tag(true)
            }
            .pickerStyle(.segmented)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }
}
