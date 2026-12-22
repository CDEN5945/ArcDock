import AppKit
import SwiftUI

struct MetronomeView: View {
    let context: ToolContext

    @State private var bpmText = "120"
    @State private var beat = 0
    @State private var tapTimes: [Date] = []
    @FocusState private var bpmIsFocused: Bool

    private var bpm: Int {
        min(max(Int(bpmText) ?? 120, 20), 300)
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Text(L10n.tr("Metronome"))
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Metronome"))
            }

            HStack(spacing: 10) {
                TextField("120", text: $bpmText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 92)
                    .focused($bpmIsFocused)
                    .onTapGesture(perform: focusBPMInput)
                    .onChange(of: bpmText) { _, value in
                        bpmText = String(value.filter(\.isNumber).prefix(3))
                    }
                Text(L10n.tr("BPM"))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L10n.tr("Tap Tempo"), systemImage: "hand.tap") {
                    tapTempo()
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 18) {
                ForEach(0..<4) { index in
                    Circle()
                        .fill(indexIsVisible(index) ? Color.accentColor : Color.secondary.opacity(0.18))
                        .frame(width: 42, height: 42)
                        .overlay {
                            Text("\(index + 1)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(indexIsVisible(index) ? .white : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .animation(.easeInOut(duration: 0.12), value: beat)
                }
            }
            .padding(.top, 4)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .task(id: bpm) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60.0 / Double(bpm)))
                guard !Task.isCancelled else { return }
                beat = beat == 8 ? 1 : beat + 1
            }
        }
        .task(id: tapTimes.last) {
            guard !tapTimes.isEmpty else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            tapTimes = []
        }
    }

    private func indexIsVisible(_ index: Int) -> Bool {
        if beat == 0 { return true }
        if beat <= 4 { return index >= beat }
        return index < beat - 4
    }

    private func tapTempo() {
        let now = Date()
        if let previous = tapTimes.last, now.timeIntervalSince(previous) > 1 {
            tapTimes = []
        }
        tapTimes.append(now)
        tapTimes = Array(tapTimes.suffix(5))
        guard tapTimes.count >= 2 else { return }

        let intervals = zip(tapTimes.dropFirst(), tapTimes).map { $0.timeIntervalSince($1) }
        let average = intervals.reduce(0, +) / Double(intervals.count)
        bpmText = String(min(max(Int((60 / average).rounded()), 20), 300))
    }

    private func focusBPMInput() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0 is DockPanel })?.makeKeyAndOrderFront(nil)
        bpmIsFocused = true
    }
}
