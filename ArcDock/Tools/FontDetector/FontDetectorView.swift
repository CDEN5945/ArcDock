
import AppKit
import SwiftUI

struct FontDetectorView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var attributedText = NSAttributedString(string: "")
    @State private var webFontNames: [String] = []

    private var fonts: [(name: String, size: CGFloat)] {
        var result: [(name: String, size: CGFloat)] = []
        var seen = Set<String>()
        attributedText.enumerateAttribute(.font, in: NSRange(location: 0, length: attributedText.length)) { value, _, _ in
            guard let font = value as? NSFont else { return }
            let key = "\(font.fontName)-\(font.pointSize)"
            if seen.insert(key).inserted {
                result.append((font.displayName ?? font.fontName, font.pointSize))
            }
        }
        return result
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Font Detector"), systemImage: "character.cursor.ibeam")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
            }

            Text(L10n.tr("Paste formatted text below to identify its font."))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            RichTextInput(text: $attributedText, webFontNames: $webFontNames)
                .frame(minHeight: 130)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
                .onTapGesture(perform: focusInput)

            if !webFontNames.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(webFontNames, id: \.self) { name in
                        Text(name)
                    }
                }
                .font(.subheadline)
            } else if fonts.isEmpty {
                Text(L10n.tr("No font information found."))
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(fonts.enumerated()), id: \.offset) { _, font in
                        HStack {
                            Text(font.name)
                            Spacer()
                            Text(String(format: "%.1f pt", font.size))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.subheadline)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }

    private func focusInput() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0 is DockPanel })?.makeKeyAndOrderFront(nil)
    }
}

private struct RichTextInput: NSViewRepresentable {
    @Binding var text: NSAttributedString
    @Binding var webFontNames: [String]

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 1, height: 130))
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = 8
        scrollView.layer?.masksToBounds = true
        let textView = FontDetectorTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        textView.isRichText = true
        textView.textColor = .labelColor
        textView.backgroundColor = .textBackgroundColor
        textView.typingAttributes[.foregroundColor] = NSColor.labelColor
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.delegate = context.coordinator
        textView.onPaste = { context.coordinator.readWebFonts() }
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
        }

        func readWebFonts() {
            parent.webFontNames = Self.fontFamilies(in: NSPasteboard.general.string(forType: .html) ?? "")
        }

        private static func fontFamilies(in html: String) -> [String] {
            guard !html.isEmpty,
                  let expression = try? NSRegularExpression(pattern: "font-family\\s*:\\s*([^;}]+)", options: [.caseInsensitive]) else { return [] }
            let range = NSRange(html.startIndex..., in: html)
            var names: [String] = []
            for match in expression.matches(in: html, range: range) {
                guard let valueRange = Range(match.range(at: 1), in: html) else { continue }
                let family = String(html[valueRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                    .split(separator: ",", maxSplits: 1).first.map(String.init)?
                    .trimmingCharacters(in: CharacterSet(charactersIn: " '\"")) ?? ""
                if !family.isEmpty && !names.contains(family) { names.append(family) }
            }
            return names
        }
    }
}

private final class FontDetectorTextView: NSTextView {
    var onPaste: (() -> Void)?

    override func paste(_ sender: Any?) {
        onPaste?()
        super.paste(sender)
    }

    override func mouseDown(with event: NSEvent) {
        NSApp.activate(ignoringOtherApps: true)
        if let panel = NSApp.windows.first(where: { $0 is DockPanel }) {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(self)
        }
        super.mouseDown(with: event)
    }
}
