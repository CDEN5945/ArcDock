import AppKit
import SwiftUI

struct PasswordGeneratorView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var length = 20.0
    @State private var useUppercase = true
    @State private var useLowercase = true
    @State private var useNumbers = true
    @State private var useSymbols = true
    @State private var excludeAmbiguous = false
    @State private var password = ""
    @State private var copied = false

    private var characterSets: [String] {
        var sets: [String] = []
        if useUppercase { sets.append("ABCDEFGHIJKLMNOPQRSTUVWXYZ") }
        if useLowercase { sets.append("abcdefghijklmnopqrstuvwxyz") }
        if useNumbers { sets.append("0123456789") }
        if useSymbols { sets.append("!@#$%^&*()-_=+[]{};:,.?/\\|") }
        if excludeAmbiguous {
            sets = sets.map { String($0.filter { !"0O1lI".contains($0) }) }
        }
        return sets
    }

    private var canGenerate: Bool { !characterSets.isEmpty }

    private func generate() {
        let sets = characterSets
        guard !sets.isEmpty else { password = ""; return }

        var generator = SystemRandomNumberGenerator()
        let allCharacters = sets.joined()
        var characters = sets.compactMap { $0.randomElement(using: &generator) }
        while characters.count < Int(length) {
            if let character = allCharacters.randomElement(using: &generator) {
                characters.append(character)
            }
        }
        password = String(characters.shuffled(using: &generator))
        copied = false
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("Password Generator"), systemImage: "key").font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close).labelStyle(.iconOnly)
            }

            HStack(spacing: 8) {
                Text(password.isEmpty ? L10n.tr("Generate a password") : password)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(copied ? L10n.tr("Copied") : L10n.tr("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(password, forType: .string)
                    copied = true
                }
                .disabled(password.isEmpty)
            }
            .padding(9)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))

            HStack {
                Text(L10n.tr("Length"))
                Slider(value: $length, in: 8...64, step: 1)
                    .onChange(of: length) { _, _ in generate() }
                Text("\(Int(length))")
                    .monospacedDigit()
                    .frame(width: 24, alignment: .trailing)
            }

            HStack(spacing: 14) {
                Toggle(L10n.tr("Uppercase"), isOn: $useUppercase)
                Toggle(L10n.tr("Lowercase"), isOn: $useLowercase)
            }
            HStack(spacing: 14) {
                Toggle(L10n.tr("Numbers"), isOn: $useNumbers)
                Toggle(L10n.tr("Symbols"), isOn: $useSymbols)
            }
            Toggle(L10n.tr("Exclude ambiguous characters"), isOn: $excludeAmbiguous)

            HStack {
                Spacer()
                Button(L10n.tr("Regenerate"), systemImage: "arrow.clockwise", action: generate)
                    .disabled(!canGenerate)
            }
        }
        .toggleStyle(.checkbox)
        .onChange(of: useUppercase) { _, _ in generate() }
        .onChange(of: useLowercase) { _, _ in generate() }
        .onChange(of: useNumbers) { _, _ in generate() }
        .onChange(of: useSymbols) { _, _ in generate() }
        .onChange(of: excludeAmbiguous) { _, _ in generate() }
        .onAppear { if password.isEmpty { generate() } }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }
}
