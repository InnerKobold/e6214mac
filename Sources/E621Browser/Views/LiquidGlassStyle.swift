import SwiftUI

// MARK: - Ambient Liquid Glass Canvas Background (Rasterized once via Metal)

struct LiquidGlassCanvasBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.07, blue: 0.14),
                    Color(red: 0.06, green: 0.11, blue: 0.21),
                    Color(red: 0.04, green: 0.08, blue: 0.16)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    Color(red: 0.12, green: 0.55, blue: 0.95).opacity(0.20),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 500
            )

            RadialGradient(
                colors: [
                    Color(red: 0.42, green: 0.28, blue: 0.88).opacity(0.14),
                    Color.clear
                ],
                center: .trailing,
                startRadius: 40,
                endRadius: 460
            )
        }
        .drawingGroup()
        .ignoresSafeArea()
    }
}

// MARK: - Liquid Glass Panel Modifier (Used for major floating bars & section cards)

struct LiquidGlassPanelModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    var tint: Color = .white
    var tintOpacity: Double = 0.04
    var isSelected: Bool = false
    var useMaterial: Bool = true

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    if useMaterial {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(.ultraThinMaterial)
                    } else {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(Color(red: 0.09, green: 0.14, blue: 0.24).opacity(0.82))
                    }

                    // Subtle color refraction tint + top inner highlight sheen in a single gradient pass
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.14),
                                    tint.opacity(tintOpacity),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isSelected
                                ? [
                                    Color.cyan.opacity(0.95),
                                    Color.accentColor.opacity(0.75),
                                    Color.cyan.opacity(0.65)
                                ]
                                : [
                                    Color.white.opacity(0.38),
                                    Color.white.opacity(0.10),
                                    Color.white.opacity(0.20)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isSelected ? 2.0 : 1.0
                    )
            }
    }
}

// MARK: - Lightweight GPU-Fast Liquid Glass Capsule (Zero CABackdropLayer overhead for pills/tags/badges)

struct LiquidGlassCapsuleModifier: ViewModifier {
    var isActive: Bool = false
    var tint: Color = .accentColor

    func body(content: Content) -> some View {
        content
            .background {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isActive
                                ? [
                                    tint.opacity(0.52),
                                    tint.opacity(0.28)
                                ]
                                : [
                                    Color.white.opacity(0.14),
                                    Color.white.opacity(0.05)
                                ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .overlay {
                Capsule(style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isActive
                                ? [
                                    Color.white.opacity(0.65),
                                    tint.opacity(0.85),
                                    Color.white.opacity(0.35)
                                ]
                                : [
                                    Color.white.opacity(0.34),
                                    Color.white.opacity(0.10),
                                    Color.white.opacity(0.20)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isActive ? 1.3 : 0.85
                    )
            }
    }
}

// MARK: - Interactive Liquid Glass Button Style

struct LiquidGlassButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var isProminent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .modifier(
                LiquidGlassCapsuleModifier(
                    isActive: isProminent || configuration.isPressed,
                    tint: tint
                )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
    }
}

extension View {
    func liquidGlassPanel(
        cornerRadius: CGFloat = 16,
        tint: Color = .white,
        tintOpacity: Double = 0.04,
        isSelected: Bool = false,
        shadowRadius: CGFloat = 0,
        useMaterial: Bool = true
    ) -> some View {
        let _ = shadowRadius
        return modifier(
            LiquidGlassPanelModifier(
                cornerRadius: cornerRadius,
                tint: tint,
                tintOpacity: tintOpacity,
                isSelected: isSelected,
                useMaterial: useMaterial
            )
        )
    }

    func liquidGlassCapsule(isActive: Bool = false, tint: Color = .accentColor) -> some View {
        modifier(LiquidGlassCapsuleModifier(isActive: isActive, tint: tint))
    }
}
