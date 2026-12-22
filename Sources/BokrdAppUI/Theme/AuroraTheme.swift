#if canImport(SwiftUI)
import SwiftUI

public enum AuroraTheme {
    public static let background = Color(red: 0.055, green: 0.063, blue: 0.094)
    public static let surface = Color(red: 0.098, green: 0.110, blue: 0.157)
    public static let surfaceElevated = Color(red: 0.137, green: 0.153, blue: 0.216)
    public static let accent = Color(red: 0.455, green: 0.420, blue: 1.000)
    public static let accentSecondary = Color(red: 0.235, green: 0.808, blue: 0.902)
    public static let textPrimary = Color.white
    public static let textSecondary = Color(white: 0.68)

    public static let heroGradient = LinearGradient(
        colors: [accent.opacity(0.65), accentSecondary.opacity(0.35), background],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static let pillGradient = LinearGradient(
        colors: [accent, accentSecondary],
        startPoint: .leading,
        endPoint: .trailing
    )

    public static let cardRadius: CGFloat = 16
    public static let coverRadius: CGFloat = 12
}
#endif
