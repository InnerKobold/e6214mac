import SwiftUI

// MARK: - Ambient Liquid Glass Canvas Background

struct LiquidGlassCanvasBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.06, blue: 0.13),
                    Color(red: 0.05, green: 0.10, blue: 0.20),
                    Color(red: 0.03, green: 0.07, blue: 0.15)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Ambient cyan-blue light orb (top-left)
            RadialGradient(
                colors: [
                    Color(red: 0.12, green: 0.55, blue: 0.95).opacity(0.22),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 520
            )

            // Ambient violet-indigo light orb (center-right)
            RadialGradient(
                colors: [
                    Color(red: 0.42, green: 0.28, blue: 0.88).opacity(0.16),
                    Color.clear
                ],
                center: .trailing,
                startRadius: 40,
                endRadius: 480
            )

            // Ambient warm gold accent orb (bottom-left)
            RadialGradient(
                colors: [
                    Color(red: 0.95, green: 0.62, blue: 0.20).opacity(0.10),
                    Color.clear
                ],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Liquid Glass Panel Modifier

struct LiquidGlassPanelModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    var tint: Color = .white
    var tintOpacity: Double = 0.04
    var isSelected: Bool = false
    var shadowRadius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)

                    // Subtle color refraction tint
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(tint.opacity(tintOpacity))

                    // Top inner specular highlight sheen
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.16),
                                    Color.white.opacity(0.03),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
            }
            .overlay {
                // Directional 3D specular glass rim border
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
                                    Color.white.opacity(0.42),
                                    Color.white.opacity(0.12),
                                    Color.white.opacity(0.05),
                                    Color.white.opacity(0.24)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isSelected ? 2.2 : 1.0
                    )
            }
            .shadow(
                color: isSelected ? Color.cyan.opacity(0.25) : Color.black.opacity(0.26),
                radius: shadowRadius,
                y: 5
            )
    }
}

// MARK: - Liquid Glass Capsule Modifier

struct LiquidGlassCapsuleModifier: ViewModifier {
    var isActive: Bool = false
    var tint: Color = .accentColor

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)

                    if isActive {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(0.45),
                                        tint.opacity(0.22)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    } else {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.04))
                    }

                    // Top glass reflection
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isActive ? 0.28 : 0.14),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            }
            .overlay {
                Capsule(style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isActive
                                ? [
                                    Color.white.opacity(0.65),
                                    tint.opacity(0.8),
                                    Color.white.opacity(0.35)
                                ]
                                : [
                                    Color.white.opacity(0.36),
                                    Color.white.opacity(0.08),
                                    Color.white.opacity(0.18)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isActive ? 1.4 : 0.9
                    )
            }
            .shadow(
                color: isActive ? tint.opacity(0.28) : Color.black.opacity(0.16),
                radius: isActive ? 8 : 4,
                y: 2
            )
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
            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension View {
    func liquidGlassPanel(
        cornerRadius: CGFloat = 16,
        tint: Color = .white,
        tintOpacity: Double = 0.04,
        isSelected: Bool = false,
        shadowRadius: CGFloat = 14
    ) -> some View {
        modifier(
            LiquidGlassPanelModifier(
                cornerRadius: cornerRadius,
                tint: tint,
                tintOpacity: tintOpacity,
                isSelected: isSelected,
                shadowRadius: shadowRadius
            )
        )
    }

    func liquidGlassCapsule(isActive: Bool = false, tint: Color = .accentColor) -> some View {
        modifier(LiquidGlassCapsuleModifier(isActive: isActive, tint: tint))
    }
}
