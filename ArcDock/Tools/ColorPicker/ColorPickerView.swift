import SwiftUI

struct ColorPickerView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @StateObject private var service = ColorPickerService()

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Eyedropper"), systemImage: "eyedropper")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Eyedropper"))
            }

            Text(L10n.tr("Choose a color anywhere on your screen."))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button(L10n.tr("Pick a Color")) {
                service.pickColor(setToolUIVisible: context.setToolUIVisible)
            }
                .buttonStyle(.borderedProminent)

            if let selectedColor = service.selectedColor, let hexValue = service.hexValue {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: selectedColor))
                        .frame(width: 48, height: 48)
//                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary, lineWidth: 1))
                    Text(hexValue)
                        .font(.system(.body, design: .monospaced).weight(.medium))
                    Spacer()
                    Button(service.copied ? L10n.tr("Copied") : L10n.tr("Copy HEX"), action: service.copyHex)
                        .buttonStyle(.bordered)
                }
                .padding(12)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            } else {
                Text(L10n.tr("No color selected"))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }

            Spacer(minLength: 0)
            colorHistory
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }

    private var colorHistory: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.tr("Recent Colors"))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(service.history, id: \.self) { hexValue in
                            Button {
                                service.selectHistoryColor(hexValue)
                            } label: {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(nsColor: service.color(from: hexValue) ?? .clear))
                                    .frame(width: 34, height: 34)
//                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .help(hexValue)
                            .accessibilityLabel(hexValue)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(height: 38)

                Button(role: .destructive, action: service.clearHistory) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .help(L10n.tr("Clear color history"))
                .accessibilityLabel(L10n.tr("Clear color history"))
            }
        }
    }
}
