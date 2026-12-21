import AppKit
import SwiftUI

@MainActor
private final class ClipboardService: ObservableObject {
    @Published private(set) var text: String?
    @Published private(set) var image: NSImage?
    @Published private(set) var isEmpty = true

    init() {
        refresh()
    }

    func refresh() {
        let pasteboard = NSPasteboard.general
        text = pasteboard.string(forType: .string)
        image = NSImage(pasteboard: pasteboard)
        isEmpty = text == nil && image == nil
    }
}

struct ClipboardView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @StateObject private var service = ClipboardService()
    @AppStorage(ClipboardPreviewSettings.heightKey)
    private var previewHeight = ClipboardPreviewSettings.defaultHeight

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Clipboard"), systemImage: "clipboard")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Refresh"), systemImage: "arrow.clockwise", action: service.refresh)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Refresh clipboard contents"))
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Clipboard"))
            }

            if service.isEmpty {
                VStack(spacing: 8) {
                    Label(L10n.tr("Clipboard is Empty"), systemImage: "clipboard")
                        .font(.headline)
                    Text(L10n.tr("Copy text or an image, then refresh to see it here."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let image = service.image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: previewHeight)
            } else {
                ScrollView {
                    Text(service.text ?? "")
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                }
                .frame(height: previewHeight)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .onAppear { context.setToolPreviewVisible(!service.isEmpty) }
        .onChange(of: service.isEmpty) { _, isEmpty in context.setToolPreviewVisible(!isEmpty) }
    }
}
