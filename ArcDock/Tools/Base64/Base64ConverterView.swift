import AppKit
import SwiftUI

struct Base64ConverterView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var input = ""
    @State private var isEncoding = true
    @State private var isURLSafe = false
    @State private var error: String?
    @State private var copied = false

    private var result: String? {
        do {
            if isEncoding {
                let encoded = Data(input.utf8).base64EncodedString()
                return isURLSafe ? encoded.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") : encoded
            }

            let compact = input.filter { !$0.isWhitespace }
            var base64 = isURLSafe
                ? compact.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                : compact
            guard base64.unicodeScalars.allSatisfy({
                (65...90).contains($0.value) || (97...122).contains($0.value) || (48...57).contains($0.value) || $0 == "+" || $0 == "/" || $0 == "="
            }) else { throw ConversionError.invalidBase64 }
            let padding = base64.prefix(while: { $0 != "=" }).count
            let suppliedPadding = base64.count - padding
            guard suppliedPadding <= 2,
                  base64.dropFirst(padding).allSatisfy({ $0 == "=" }),
                  base64.count % 4 != 1 else { throw ConversionError.invalidBase64 }
            if suppliedPadding > 0 && base64.count % 4 != 0 { throw ConversionError.invalidBase64 }
            base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
            guard let data = Data(base64Encoded: base64), let decoded = String(data: data, encoding: .utf8) else {
                throw ConversionError.invalidBase64
            }
            return decoded
        } catch {
            return nil
        }
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("Base64 Converter"), systemImage: "character.textbox").font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close).labelStyle(.iconOnly)
            }

            HStack {
                Picker(L10n.tr("Mode"), selection: $isEncoding) {
                    Text(L10n.tr("Encode")).tag(true)
                    Text(L10n.tr("Decode")).tag(false)
                }
                .pickerStyle(.segmented)
                Toggle(L10n.tr("URL-safe"), isOn: $isURLSafe).toggleStyle(.checkbox)
            }
            .onChange(of: isEncoding) { _, _ in error = nil; copied = false }
            .onChange(of: isURLSafe) { _, _ in error = nil; copied = false }

            Text(L10n.tr("Input"))
                .font(.subheadline.weight(.medium))
            TextEditor(text: $input)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                .frame(minHeight: 70, maxHeight: 90)
                .onChange(of: input) { _, _ in error = nil; copied = false }

            HStack {
                Button(L10n.tr("Paste"), systemImage: "doc.on.clipboard") {
                    input = NSPasteboard.general.string(forType: .string) ?? ""
                }
                Button(L10n.tr("Swap"), systemImage: "arrow.up.arrow.down") {
                    guard let result else { error = L10n.tr("Invalid Base64 format."); return }
                    input = result
                    isEncoding.toggle()
                }
                .disabled(result == nil)
                Spacer()
                Button(L10n.tr("Clear"), systemImage: "trash") {
                    input = ""
                    error = nil
                    copied = false
                }
            }

            HStack {
                Text(L10n.tr("Output")).font(.subheadline.weight(.medium))
                Spacer()
                Button(copied ? L10n.tr("Copied") : L10n.tr("Copy Result"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                    guard let result else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(result, forType: .string)
                    copied = true
                }
                .disabled(result == nil)
            }
            ScrollView {
                Text(result ?? (error == nil ? "" : L10n.tr("Invalid Base64 format.")))
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .foregroundStyle(result == nil && !input.isEmpty ? .red : .primary)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
                    .padding(8)
            }
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            .frame(minHeight: 45, maxHeight: 70)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .onChange(of: result) { _, newValue in error = newValue == nil && !input.isEmpty && !isEncoding ? L10n.tr("Invalid Base64 format.") : nil }
    }
}

private enum ConversionError: Error {
    case invalidBase64
}
