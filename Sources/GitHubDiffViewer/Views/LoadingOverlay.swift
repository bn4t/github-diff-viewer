import SwiftUI

struct LoadingOverlay: View {
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)

            Text(message)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .liquidGlassPanel(cornerRadius: 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
