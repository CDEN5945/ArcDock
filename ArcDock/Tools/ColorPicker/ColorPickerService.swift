import AppKit
import SwiftUI

@MainActor
final class ColorPickerService: ObservableObject {
    private static let historyKey = "colorPickerHistory"
    private static let historyLimit = 12

    @Published private(set) var selectedColor: NSColor?
    @Published private(set) var copied = false
    @Published private(set) var history = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
    @Published private(set) var hexValue: String?

    func pickColor(setToolUIVisible: @escaping (Bool) -> Void) {
        setToolUIVisible(false)
        NSColorSampler().show(selectionHandler: { [weak self] color in
            Task { @MainActor in
                defer { setToolUIVisible(true) }
                guard let color, let hexValue = Self.hexValue(for: color) else { return }
                self?.selectedColor = color
                self?.hexValue = hexValue
                self?.copied = false
                self?.record(hexValue)
            }
        })
    }

    func selectHistoryColor(_ hexValue: String) {
        guard let color = color(from: hexValue) else { return }
        selectedColor = color
        self.hexValue = hexValue
        copied = false
        record(hexValue)
    }

    func clearHistory() {
        history = []
        UserDefaults.standard.removeObject(forKey: Self.historyKey)
    }

    func copyHex() {
        guard let hexValue else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(hexValue, forType: .string)
        copied = true
    }

    private func record(_ hexValue: String) {
        history.removeAll { $0 == hexValue }
        history.insert(hexValue, at: 0)
        history = Array(history.prefix(Self.historyLimit))
        UserDefaults.standard.set(history, forKey: Self.historyKey)
    }

    func color(from hexValue: String) -> NSColor? {
        let digits = hexValue.hasPrefix("#") ? String(hexValue.dropFirst()) : hexValue
        guard let value = UInt64(digits, radix: 16), digits.count == 6 else { return nil }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: 1.0
        )
    }

    private static func hexValue(for color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return String(
            format: "#%02X%02X%02X",
            Int((rgb.redComponent * 255).rounded()),
            Int((rgb.greenComponent * 255).rounded()),
            Int((rgb.blueComponent * 255).rounded())
        )
    }
}
