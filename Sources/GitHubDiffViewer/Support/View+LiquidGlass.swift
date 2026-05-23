import SwiftUI

extension View {
    @ViewBuilder
    func liquidGlassPanel(cornerRadius: CGFloat = 12, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    func designGlass(cornerRadius: CGFloat = 8, interactive: Bool = false) -> some View {
        self
            .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AppDesign.glassStroke, lineWidth: 1)
            }
            .liquidGlassPanel(cornerRadius: cornerRadius, interactive: interactive)
    }

    func fullHitArea() -> some View {
        contentShape(Rectangle())
    }
}
