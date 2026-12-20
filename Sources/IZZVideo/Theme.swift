import AppKit
import IZZVideoCore
import SwiftUI

struct ThemePalette {
    let mode: AppThemeMode
    let usesGlassMaterial: Bool
    let nsMaterial: NSVisualEffectView.Material
    let windowTint: Color

    let background: Color
    let card: Color
    let cardElevated: Color
    let inputFill: Color
    let terminalFill: Color

    let border: Color
    let borderHover: Color
    let specularTop: Color

    let accent: Color
    let accentHover: Color
    let accentPressed: Color
    let accentSoft: Color
    let accentForeground: Color

    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color

    let success: Color
    let warning: Color
    let error: Color

    static let signalOrange = Color(hex: 0xFD4607)
    static let pureBlack = Color(hex: 0x000000)
    static let studioWhite = Color(hex: 0xFEFEFD)

    static func forMode(_ mode: AppThemeMode) -> ThemePalette {
        switch mode {
        case .signalGlass:
            return ThemePalette(
                mode: mode,
                usesGlassMaterial: true,
                nsMaterial: .hudWindow,
                windowTint: Color(hex: 0x050505, alpha: 0.56),
                background: Color(hex: 0x060606, alpha: 0.42),
                card: Color(hex: 0x0D0D0E, alpha: 0.68),
                cardElevated: Color(hex: 0x1A1A1C, alpha: 0.78),
                inputFill: Color(hex: 0x000000, alpha: 0.58),
                terminalFill: Color(hex: 0x000000, alpha: 0.78),
                border: Color(hex: 0xFEFEFD, alpha: 0.14),
                borderHover: Color(hex: 0xFD4607, alpha: 0.62),
                specularTop: Color(hex: 0xFEFEFD, alpha: 0.22),
                accent: signalOrange,
                accentHover: Color(hex: 0xFF5D26),
                accentPressed: Color(hex: 0xD93900),
                accentSoft: Color(hex: 0xFD4607, alpha: 0.18),
                accentForeground: pureBlack,
                textPrimary: studioWhite,
                textSecondary: Color(hex: 0xFEFEFD, alpha: 0.74),
                textMuted: Color(hex: 0xFEFEFD, alpha: 0.48),
                success: Color(hex: 0x34D399),
                warning: Color(hex: 0xFBBF24),
                error: Color(hex: 0xF87171)
            )

        case .appleGlass:
            return ThemePalette(
                mode: mode,
                usesGlassMaterial: true,
                nsMaterial: .underWindowBackground,
                windowTint: Color(hex: 0x141416, alpha: 0.34),
                background: Color.clear,
                card: Color(hex: 0xFFFFFF, alpha: 0.08),
                cardElevated: Color(hex: 0xFFFFFF, alpha: 0.14),
                inputFill: Color(hex: 0x000000, alpha: 0.32),
                terminalFill: Color(hex: 0x000000, alpha: 0.55),
                border: Color(hex: 0xFEFEFD, alpha: 0.20),
                borderHover: Color(hex: 0xFD4607, alpha: 0.70),
                specularTop: Color(hex: 0xFEFEFD, alpha: 0.34),
                accent: signalOrange,
                accentHover: Color(hex: 0xFF5E28),
                accentPressed: Color(hex: 0xDC3A00),
                accentSoft: Color(hex: 0xFD4607, alpha: 0.20),
                accentForeground: pureBlack,
                textPrimary: studioWhite,
                textSecondary: Color(hex: 0xFEFEFD, alpha: 0.78),
                textMuted: Color(hex: 0xFEFEFD, alpha: 0.54),
                success: Color(hex: 0x34D399),
                warning: Color(hex: 0xFBBF24),
                error: Color(hex: 0xF87171)
            )

        case .oledBlack:
            return ThemePalette(
                mode: mode,
                usesGlassMaterial: false,
                nsMaterial: .windowBackground,
                windowTint: pureBlack,
                background: pureBlack,
                card: Color(hex: 0x0E0E0F),
                cardElevated: Color(hex: 0x18181A),
                inputFill: Color(hex: 0x070708),
                terminalFill: pureBlack,
                border: Color(hex: 0xFEFEFD, alpha: 0.13),
                borderHover: Color(hex: 0xFD4607, alpha: 0.75),
                specularTop: Color(hex: 0xFEFEFD, alpha: 0.10),
                accent: signalOrange,
                accentHover: Color(hex: 0xFF5D26),
                accentPressed: Color(hex: 0xD93900),
                accentSoft: Color(hex: 0xFD4607, alpha: 0.16),
                accentForeground: pureBlack,
                textPrimary: studioWhite,
                textSecondary: Color(hex: 0xFEFEFD, alpha: 0.72),
                textMuted: Color(hex: 0xFEFEFD, alpha: 0.46),
                success: Color(hex: 0x34D399),
                warning: Color(hex: 0xFBBF24),
                error: Color(hex: 0xEF4444)
            )
        }
    }
}

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue = ThemePalette.forMode(.signalGlass)
}

extension EnvironmentValues {
    var palette: ThemePalette {
        get { self[ThemePaletteKey.self] }
        set { self[ThemePaletteKey.self] = newValue }
    }
}

enum BrandAssets {
    static let logoImage: NSImage? = {
        if let url = Bundle.main.url(forResource: "BrandLogo", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        let devURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/BrandLogo.png")
        return NSImage(contentsOf: devURL)
    }()

    static let menuBarTemplateImage: NSImage? = {
        let img: NSImage? = {
            if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
               let loaded = NSImage(contentsOf: url) {
                return loaded
            }
            let devURL = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/MenuBarIcon@2x.png")
            return NSImage(contentsOf: devURL)
        }()
        if let img {
            img.isTemplate = true
            img.size = NSSize(width: 24, height: 14)
        }
        return img
    }()
}

struct VisualEffectGlass: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

struct GlassWindowBackdrop: View {
    let palette: ThemePalette

    var body: some View {
        ZStack {
            if palette.usesGlassMaterial {
                VisualEffectGlass(material: palette.nsMaterial, blendingMode: .behindWindow)
                    .ignoresSafeArea()
                palette.windowTint
                    .ignoresSafeArea()

                // Subtle Signal Orange radial aura in top corner matching Apple Liquid Glass depth
                RadialGradient(
                    colors: [
                        ThemePalette.signalOrange.opacity(palette.mode == .appleGlass ? 0.10 : 0.14),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 340
                )
                .ignoresSafeArea()
            } else {
                ThemePalette.pureBlack
                    .ignoresSafeArea()
            }
        }
    }
}

struct GlassCardModifier: ViewModifier {
    @Environment(\.palette) private var palette
    var cornerRadius: CGFloat = 14
    var highlightBorder: Color? = nil

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(palette.card)
                    .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                highlightBorder ?? palette.specularTop,
                                highlightBorder ?? palette.border
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 14, highlightBorder: Color? = nil) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, highlightBorder: highlightBorder))
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

@MainActor
final class StateBox<Value>: ObservableObject {
    @Published var value: Value

    init(_ value: Value) {
        self.value = value
    }
}

struct HoverSurfaceModifier: ViewModifier {
    let normalBackground: Color
    let hoverBackground: Color
    let normalBorder: Color
    let hoverBorder: Color
    let cornerRadius: CGFloat
    var isEnabled: Bool = true

    @StateObject private var hoverBox = StateBox(false)

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(hoverBox.value && isEnabled ? hoverBackground : normalBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(hoverBox.value && isEnabled ? hoverBorder : normalBorder, lineWidth: 1)
            )
            .animation(.easeOut(duration: 0.14), value: hoverBox.value)
            .onHover { hovering in
                hoverBox.value = hovering
            }
    }
}

extension View {
    func hoverSurface(
        normalBackground: Color,
        hoverBackground: Color,
        normalBorder: Color,
        hoverBorder: Color,
        cornerRadius: CGFloat = 10,
        isEnabled: Bool = true
    ) -> some View {
        modifier(HoverSurfaceModifier(
            normalBackground: normalBackground,
            hoverBackground: hoverBackground,
            normalBorder: normalBorder,
            hoverBorder: hoverBorder,
            cornerRadius: cornerRadius,
            isEnabled: isEnabled
        ))
    }
}
