import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
private final class ScreenshotService: ObservableObject {
    @Published private(set) var image: NSImage?
    @Published private(set) var isCapturing = false
    @Published var errorMessage: String?

    func capture(onStart: () -> Void, onFinish: @escaping () -> Void) {
        guard !isCapturing else { return }
        isCapturing = true
        onStart()
        let previousChangeCount = NSPasteboard.general.changeCount
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-c"]
        process.terminationHandler = { [weak self] process in
            Task { @MainActor in
                onFinish()
                guard let self else { return }
                self.isCapturing = false
                guard process.terminationStatus == 0,
                      NSPasteboard.general.changeCount != previousChangeCount,
                      let image = NSImage(pasteboard: .general) else { return }
                self.image = image
                self.errorMessage = nil
            }
        }

        do {
            try process.run()
        } catch {
            isCapturing = false
            onFinish()
            errorMessage = L10n.format("Could Not Start Screen Capture: %@", error.localizedDescription)
        }
    }

    func save() {
        guard let image,
              let data = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: data),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = L10n.tr("Screenshot.png")
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try png.write(to: url)
        } catch {
            errorMessage = L10n.format("Could Not Save Screenshot: %@", error.localizedDescription)
        }
    }
}

struct ScreenshotView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @StateObject private var service = ScreenshotService()
    @AppStorage(ScreenshotPreviewSettings.heightKey)
    private var previewHeight = ScreenshotPreviewSettings.defaultHeight

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Screenshot"), systemImage: "viewfinder")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Screenshot"))
            }

            Text(L10n.tr("Select an area of the screen to capture. The screenshot is copied to the clipboard."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(L10n.tr("If prompted, allow ArcDock to record your screen in System Settings."))
                .font(.caption)
                .foregroundStyle(.tertiary)

            Button(service.isCapturing ? L10n.tr("Select an Area") : L10n.tr("Capture Area"), systemImage: "viewfinder") {
                service.capture(
                    onStart: { context.setToolUIVisible(false) },
                    onFinish: { context.setToolUIVisible(true) }
                )
            }
                .buttonStyle(.borderedProminent)
                .disabled(service.isCapturing)

            if let image = service.image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: previewHeight)
                    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))

                Button(L10n.tr("Save Screenshot…"), systemImage: "square.and.arrow.down", action: service.save)
                    .buttonStyle(.bordered)
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .onChange(of: service.image != nil) { _, hasImage in context.setToolPreviewVisible(hasImage) }
        .alert(L10n.tr("Screenshot Error"), isPresented: Binding(
            get: { service.errorMessage != nil },
            set: { if !$0 { service.errorMessage = nil } }
        )) {
            Button(L10n.tr("OK"), role: .cancel) { service.errorMessage = nil }
        } message: {
            Text(service.errorMessage ?? "")
        }
    }
}
