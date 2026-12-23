#if canImport(SwiftUI)
import SwiftUI

/// Aurora ocean-midnight palette & glass surfaces matched 1-to-1 to `andarcanum/Tadami-Aniyomi-fork`.
public enum AuroraTheme {
    public static let background = Color(red: 0.031, green: 0.055, blue: 0.086)
    public static let backgroundDeep = Color(red: 0.020, green: 0.035, blue: 0.059)
    public static let surface = Color(red: 0.078, green: 0.125, blue: 0.184).opacity(0.76)
    public static let surfaceSolid = Color(red: 0.075, green: 0.118, blue: 0.173)
    public static let surfaceElevated = Color(red: 0.118, green: 0.176, blue: 0.251).opacity(0.88)
    public static let glassBorder = Color(red: 0.56, green: 0.78, blue: 1.0).opacity(0.16)
    public static let accent = Color(red: 0.075, green: 0.620, blue: 1.000)       // Tadami sky blue
    public static let accentSecondary = Color(red: 0.24, green: 0.78, blue: 1.0)
    public static let textPrimary = Color.white
    public static let textSecondary = Color(red: 0.67, green: 0.74, blue: 0.83)

    public static let heroGradient = LinearGradient(
        colors: [
            Color(red: 0.09, green: 0.29, blue: 0.48).opacity(0.92),
            Color(red: 0.045, green: 0.090, blue: 0.145)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static let pillGradient = LinearGradient(
        colors: [accent, Color(red: 0.05, green: 0.49, blue: 0.90)],
        startPoint: .top,
        endPoint: .bottom
    )

    public static let cardRadius: CGFloat = 22
    public static let rowRadius: CGFloat = 18
    public static let coverRadius: CGFloat = 12
}

/// Shared Tadami Aurora atmospheric midnight-blue background with soft top-right radial glow.
public struct AuroraBackdrop: View {
    public init() {}

    public var body: some View {
        ZStack {
            AuroraTheme.backgroundDeep
            RadialGradient(
                colors: [
                    AuroraTheme.accent.opacity(0.18),
                    Color(red: 0.05, green: 0.14, blue: 0.24).opacity(0.28),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 420
            )
            RadialGradient(
                colors: [
                    Color(red: 0.10, green: 0.25, blue: 0.42).opacity(0.20),
                    Color.clear
                ],
                center: .bottom,
                startRadius: 40,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
    }
}

/// Translucent glass pill switcher matching Tadami's `Anime | Manga | Novel` bar.
public struct AuroraPillSwitcher<Value: Hashable>: View {
    public let options: [(Value, String)]
    @Binding public var selection: Value

    public init(options: [(Value, String)], selection: Binding<Value>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, label in
                let isSelected = selection == value
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                        selection = value
                    }
                } label: {
                    Text(label)
                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .white : AuroraTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(AuroraTheme.accent.opacity(0.26))
                                    .overlay(
                                        Capsule().stroke(AuroraTheme.accent.opacity(0.65), lineWidth: 1)
                                    )
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(AuroraTheme.surface)
                .overlay(Capsule().stroke(AuroraTheme.glassBorder, lineWidth: 1))
        )
    }
}

public extension View {
    func auroraGlassCard(cornerRadius: CGFloat = AuroraTheme.cardRadius) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AuroraTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(AuroraTheme.glassBorder, lineWidth: 1)
                    )
            )
    }

    func auroraCircleIconButton() -> some View {
        self
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(
                Circle()
                    .fill(AuroraTheme.surfaceElevated)
                    .overlay(Circle().stroke(AuroraTheme.glassBorder, lineWidth: 1))
            )
    }
}
#endif
