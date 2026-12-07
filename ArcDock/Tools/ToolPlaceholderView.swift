import SwiftUI

struct ToolPlaceholderView: View {
    let title: String
    let symbol: String
    let close: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 28))
            Text(title)
                .font(.headline)
            Text(L10n.tr("This tool is not available yet."))
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(L10n.tr("Back to Tool Panel"), action: close)
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }
}
