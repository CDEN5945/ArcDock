import AppKit
import SwiftUI

struct TextCleanerView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var attributedText = NSAttributedString(string: "")
    @State private var copied = false

    private var plainText: String { attributedText.string }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Text Cleaner"), systemImage: "sparkles")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
            }

            Text(L10n.tr("Paste formatted text below to remove its formatting."))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            RichTextInput(text: $attributedText, copied: $copied)
                .frame(minHeight: 130)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))

            HStack {
                Spacer()
                Button(copied ? L10n.tr("Copied") : L10n.tr("Copy Plain Text"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(plainText, forType: .string)
                    copied = true
                }
                .disabled(plainText.isEmpty)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }
}

private struct RichTextInput: NSViewRepresentable {
    @Binding var text: NSAttributedString
    @Binding var copied: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 1, height: 130))
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = 8
        scrollView.layer?.masksToBounds = true
        let textView = TextCleanerTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        textView.isRichText = true
        textView.textColor = .labelColor
        textView.backgroundColor = .textBackgroundColor
        textView.typingAttributes[.foregroundColor] = NSColor.labelColor
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.delegate = context.coordinator
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let width = scrollView.contentSize.width
        if textView.frame.width != width {
            textView.setFrameSize(NSSize(width: width, height: max(textView.frame.height, scrollView.contentSize.height)))
        }
        if !textView.attributedString().isEqual(to: text) {
            textView.textStorage?.setAttributedString(text)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RichTextInput
        init(_ parent: RichTextInput) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.attributedString()
            parent.copied = false
        }
    }
}

private final class TextCleanerTextView: NSTextView {
    override func mouseDown(with event: NSEvent) {
        NSApp.activate(ignoringOtherApps: true)
        if let panel = NSApp.windows.first(where: { $0 is DockPanel }) {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(self)
        }
        super.mouseDown(with: event)
    }
}
