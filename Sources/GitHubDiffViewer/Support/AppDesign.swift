import SwiftUI

enum AppDesign {
    static let windowBackground = Color(hex: 0x1C1C1E)
    static let sidebarBackground = Color(hex: 0x19191B)
    static let codeBackground = Color(hex: 0x1B1B1D)
    static let gutterBackground = Color(hex: 0x161618)
    static let glassFill = Color.white.opacity(0.094)
    static let glassFillStrong = Color(hex: 0x3A3A3C).opacity(0.70)
    static let glassStroke = Color.white.opacity(0.15)
    static let hairline = Color.white.opacity(0.078)
    static let textPrimary = Color(hex: 0xF5F5F7)
    static let textSecondary = Color.white.opacity(0.60)
    static let textTertiary = Color.white.opacity(0.35)
    static let accent = Color(hex: 0x0A84FF)
    static let accentSoft = Color(hex: 0x0A84FF).opacity(0.18)
    static let statusOpen = Color(hex: 0x3FB950)
    static let deletion = Color(hex: 0xF85149)
    static let additionBackground = Color(hex: 0x2EA043).opacity(0.12)
    static let additionGutter = Color(hex: 0x2EA043).opacity(0.22)
    static let deletionBackground = Color(hex: 0xF85149).opacity(0.10)
    static let deletionGutter = Color(hex: 0xF85149).opacity(0.20)
    static let hunkBackground = Color(hex: 0x388BFD).opacity(0.10)
    static let hunkText = Color(hex: 0x58A6FF)

    static let uiFont = Font.system(.body, design: .default)
    static let monoFont = Font.system(.body, design: .monospaced)
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct HairlineDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppDesign.hairline)
            .frame(height: 1)
    }
}
