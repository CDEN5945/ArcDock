import AppKit
import SwiftUI

struct QuickNoteView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @AppStorage("quickNote.text") private var note = ""
    @State private var copied = false

    private var lineCount: Int {
        note.isEmpty ? 0 : note.components(separatedBy: .newlines).count
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("Quick Note"), systemImage: "note.text").font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close).labelStyle(.iconOnly)
            }

            TextEditor(text: $note)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                .onChange(of: note) { _, _ in copied = false }

            HStack {
                Text(String(format: L10n.tr("%@ characters · %@ lines"), note.count.formatted(), lineCount.formatted()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L10n.tr("Clear"), systemImage: "trash") {
                    note = ""
                }
                Button(copied ? L10n.tr("Copied") : L10n.tr("Copy All"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(note, forType: .string)
                    copied = true
                }
                .disabled(note.isEmpty)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }
}
