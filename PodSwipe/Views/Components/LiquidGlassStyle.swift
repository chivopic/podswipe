import SwiftUI

/// Lightweight Apple Liquid Glass surface helper:
/// Uses native iOS 26+ `.glassEffect(...)` on supported OS versions (including iOS 27),
/// and falls back cleanly to translucent system materials with hairline specular borders on iOS 17–25.
struct LiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let tint: Color?

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(resolvedGlass, in: shape)
        } else {
            fallbackSurface(content)
        }
        #else
        fallbackSurface(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var resolvedGlass: Glass {
        var glass: Glass = .regular
        if let tint {
            glass = glass.tint(tint)
        }
        if interactive {
            glass = glass.interactive()
        }
        return glass
    }
    #endif

    @ViewBuilder
    private func fallbackSurface(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.10))
                    }
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(colorScheme == .dark ? 0.28 : 0.65),
                                .white.opacity(colorScheme == .dark ? 0.06 : 0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                }
            }
            .shadow(
                color: .black.opacity(colorScheme == .dark ? 0.28 : 0.07),
                radius: 12,
                y: 6
            )
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S = RoundedRectangle(cornerRadius: 20, style: .continuous),
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(LiquidGlassModifier(shape: shape, interactive: interactive, tint: tint))
    }

    func liquidGlassCapsule(interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(LiquidGlassModifier(shape: Capsule(), interactive: interactive, tint: tint))
    }
}

/// Subtle Apple-style ambient background that adapts cleanly to Light and Dark Mode.
struct AmbientBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (colorScheme == .dark ? Color(red: 0.05, green: 0.06, blue: 0.09) : Color(uiColor: .systemGroupedBackground))
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color.indigo.opacity(colorScheme == .dark ? 0.22 : 0.10),
                    Color.blue.opacity(colorScheme == .dark ? 0.08 : 0.04),
                    .clear
                ],
                center: .top,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()
        }
    }
}
