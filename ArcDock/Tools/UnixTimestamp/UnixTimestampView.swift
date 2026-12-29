import AppKit
import SwiftUI

struct UnixTimestampView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var isTimestampToDate = true
    @State private var isMilliseconds = false
    @State private var input = ""
    @State private var copiedValue: String?

    private var result: String? {
        if isTimestampToDate {
            guard let value = Double(input.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else { return nil }
            let seconds = isMilliseconds ? value / 1_000 : value
            guard abs(seconds) < 253_402_300_800 else { return nil }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
            return formatter.string(from: Date(timeIntervalSince1970: seconds))
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        guard let date = formatter.date(from: input.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let timestamp = date.timeIntervalSince1970 * (isMilliseconds ? 1_000 : 1)
        return String(Int64(timestamp.rounded(.down)))
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("Unix Timestamp"), systemImage: "clock.arrow.circlepath").font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close).labelStyle(.iconOnly)
            }

            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let seconds = String(Int64(timeline.date.timeIntervalSince1970))
                let milliseconds = String(Int64(timeline.date.timeIntervalSince1970 * 1_000))
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.tr("Current Unix Timestamp")).font(.subheadline.weight(.medium))
                    HStack {
                        liveTimestamp(seconds, unit: "s")
                        liveTimestamp(milliseconds, unit: "ms")
                    }
                }
            }

            Picker(L10n.tr("Conversion"), selection: $isTimestampToDate) {
                Text(L10n.tr("Timestamp to Date")).tag(true)
                Text(L10n.tr("Date to Timestamp")).tag(false)
            }
            .pickerStyle(.segmented)
            Picker(L10n.tr("Unit"), selection: $isMilliseconds) {
                Text(L10n.tr("Seconds (s)")).tag(false)
                Text(L10n.tr("Milliseconds (ms)")).tag(true)
            }
            .pickerStyle(.segmented)

            Text(isTimestampToDate ? L10n.tr("Timestamp") : L10n.tr("Local Date and Time"))
                .font(.subheadline.weight(.medium))
            HStack {
                TextField(isTimestampToDate ? "1700000000" : "2023-11-14 22:13:20.000", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                Button(L10n.tr("Now"), systemImage: "clock") {
                    let now = Date()
                    if isTimestampToDate {
                        input = String(Int64(now.timeIntervalSince1970 * (isMilliseconds ? 1_000 : 1)))
                    } else {
                        let formatter = DateFormatter()
                        formatter.locale = Locale(identifier: "en_US_POSIX")
                        formatter.timeZone = .current
                        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
                        input = formatter.string(from: now)
                    }
                }
            }

            HStack {
                Text(L10n.tr("Result")).font(.subheadline.weight(.medium))
                Spacer()
                Button(copiedValue == result ? L10n.tr("Copied") : L10n.tr("Copy Result"), systemImage: copiedValue == result ? "checkmark" : "doc.on.doc") {
                    if let result { copy(result) }
                }
                .disabled(result == nil)
            }
            Text(result ?? (input.isEmpty ? "" : L10n.tr("Invalid date or timestamp.")))
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(result == nil && !input.isEmpty ? .red : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                .padding(8)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .onChange(of: input) { _, _ in copiedValue = nil }
        .onChange(of: isTimestampToDate) { _, _ in copiedValue = nil }
        .onChange(of: isMilliseconds) { _, _ in copiedValue = nil }
    }

    private func liveTimestamp(_ value: String, unit: String) -> some View {
        Button {
            copy(value)
        } label: {
            HStack(spacing: 5) {
                Text(value).font(.system(.body, design: .monospaced))
                Text(unit).font(.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(7)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .help(L10n.tr("Click to copy"))
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copiedValue = value
    }
}
