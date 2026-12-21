import AppKit
import SwiftUI

private struct ConverterUnit: Identifiable {
    let name: String
    let symbol: String
    let scale: Double
    let offset: Double

    var id: String { symbol }
    func toBase(_ value: Double) -> Double { value * scale + offset }
    func fromBase(_ value: Double) -> Double { (value - offset) / scale }
}

private enum ConverterCategory: String, CaseIterable, Identifiable {
    case length = "Length"
    case mass = "Mass"
    case speed = "Speed"
    case temperature = "Temperature"
    case area = "Area"
    case volume = "Volume"
    case time = "Time"

    var id: String { rawValue }

    var units: [ConverterUnit] {
        switch self {
        case .length: [
            .init(name: "Meters", symbol: "m", scale: 1, offset: 0),
            .init(name: "Kilometers", symbol: "km", scale: 1_000, offset: 0),
            .init(name: "Centimeters", symbol: "cm", scale: 0.01, offset: 0),
            .init(name: "Millimeters", symbol: "mm", scale: 0.001, offset: 0),
            .init(name: "Miles", symbol: "mi", scale: 1_609.344, offset: 0),
            .init(name: "Yards", symbol: "yd", scale: 0.9144, offset: 0),
            .init(name: "Feet", symbol: "ft", scale: 0.3048, offset: 0),
            .init(name: "Inches", symbol: "in", scale: 0.0254, offset: 0)
        ]
        case .mass: [
            .init(name: "Kilograms", symbol: "kg", scale: 1, offset: 0),
            .init(name: "Grams", symbol: "g", scale: 0.001, offset: 0),
            .init(name: "Milligrams", symbol: "mg", scale: 0.000001, offset: 0),
            .init(name: "Pounds", symbol: "lb", scale: 0.45359237, offset: 0),
            .init(name: "Ounces", symbol: "oz", scale: 0.028349523125, offset: 0)
        ]
        case .speed: [
            .init(name: "Meters per second", symbol: "m/s", scale: 1, offset: 0),
            .init(name: "Kilometers per hour", symbol: "km/h", scale: 1 / 3.6, offset: 0),
            .init(name: "Miles per hour", symbol: "mph", scale: 0.44704, offset: 0),
            .init(name: "Knots", symbol: "kn", scale: 0.5144444444, offset: 0)
        ]
        case .temperature: [
            .init(name: "Celsius", symbol: "°C", scale: 1, offset: 0),
            .init(name: "Fahrenheit", symbol: "°F", scale: 5 / 9, offset: -32 * 5 / 9),
            .init(name: "Kelvin", symbol: "K", scale: 1, offset: -273.15)
        ]
        case .area: [
            .init(name: "Square meters", symbol: "m²", scale: 1, offset: 0),
            .init(name: "Square kilometers", symbol: "km²", scale: 1_000_000, offset: 0),
            .init(name: "Square feet", symbol: "ft²", scale: 0.09290304, offset: 0),
            .init(name: "Acres", symbol: "ac", scale: 4_046.8564224, offset: 0),
            .init(name: "Hectares", symbol: "ha", scale: 10_000, offset: 0)
        ]
        case .volume: [
            .init(name: "Liters", symbol: "L", scale: 1, offset: 0),
            .init(name: "Milliliters", symbol: "mL", scale: 0.001, offset: 0),
            .init(name: "Cubic meters", symbol: "m³", scale: 1_000, offset: 0),
            .init(name: "US gallons", symbol: "gal", scale: 3.785411784, offset: 0),
            .init(name: "US fluid ounces", symbol: "fl oz", scale: 0.0295735295625, offset: 0)
        ]
        case .time: [
            .init(name: "Seconds", symbol: "s", scale: 1, offset: 0),
            .init(name: "Minutes", symbol: "min", scale: 60, offset: 0),
            .init(name: "Hours", symbol: "h", scale: 3_600, offset: 0),
            .init(name: "Days", symbol: "d", scale: 86_400, offset: 0),
            .init(name: "Weeks", symbol: "wk", scale: 604_800, offset: 0)
        ]
        }
    }
}

struct UnitConverterView: View {
    let context: ToolContext

    @State private var category = ConverterCategory.length
    @State private var inputUnit = "m"
    @State private var outputUnit = "km"
    @State private var inputText = "1"
    @FocusState private var inputIsFocused: Bool

    private var input: ConverterUnit { category.units.first { $0.id == inputUnit } ?? category.units[0] }
    private var output: ConverterUnit { category.units.first { $0.id == outputUnit } ?? category.units[1] }
    private var result: String {
        guard let value = Double(inputText) else { return "" }
        let converted = output.fromBase(input.toBase(value))
        return converted.formatted(.number.precision(.fractionLength(0...8)))
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Picker(L10n.tr("Category"), selection: $category) {
                    ForEach(ConverterCategory.allCases) { item in
                        Text(L10n.tr(item.rawValue)).tag(item)
                    }
                }
                .pickerStyle(.menu)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Unit Converter"))
            }

            HStack(alignment: .top, spacing: 12) {
                unitColumn(selectedUnit: $inputUnit) {
                    valueField {
                        TextField("0", text: $inputText)
                            .textFieldStyle(.plain)
                            .font(.title2.monospacedDigit())
                            .focused($inputIsFocused)
                            .onTapGesture(perform: focusInput)
                    }
                }
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                    .padding(.top, 16)
                unitColumn(selectedUnit: $outputUnit) {
                    valueField {
                        HStack(spacing: 6) {
                            Text(result.isEmpty ? " " : result)
                                .font(.title2.monospacedDigit())
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                            Button(action: copyResult) {
                                Image(systemName: "doc.on.doc")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .disabled(result.isEmpty)
                            .help(L10n.tr("Copy Result"))
                            .accessibilityLabel(L10n.tr("Copy Result"))
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .onChange(of: category) { _, newCategory in
            inputUnit = newCategory.units[0].id
            outputUnit = newCategory.units[1].id
        }
    }

    private func unitColumn<Content: View>(selectedUnit: Binding<String>, @ViewBuilder value: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            value()
            Picker(L10n.tr("Unit"), selection: selectedUnit) {
                ForEach(category.units) { item in
                    Text("\(L10n.tr(item.name)) (\(item.symbol))").tag(item.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }

    private func valueField<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary, lineWidth: 1))
    }

    private func focusInput() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0 is DockPanel })?.makeKeyAndOrderFront(nil)
        inputIsFocused = true
    }

    private func copyResult() {
        guard !result.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result, forType: .string)
    }
}
