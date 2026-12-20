import IZZVideoCore
import SwiftUI

struct HeaderView: View {
    @ObservedObject var service: YTDLPService
    let onTapBrowserIntegration: () -> Void
    let onTapFolderRouting: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            // Room for macOS traffic lights
            Spacer().frame(width: 68)

            HStack(spacing: 7) {
                if let logo = BrandAssets.logoImage {
                    Image(nsImage: logo)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(palette.specularTop, lineWidth: 1)
                        )
                }

                Text("IZZ Video")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textPrimary)

                Text("2.0")
                    .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accent))
            }

            Spacer()

            HStack(spacing: 6) {
                // App Mode Switcher (Window vs Menu Bar Only)
                Menu {
                    ForEach(AppRunMode.allCases) { mode in
                        Button {
                            service.appRunMode = mode
                        } label: {
                            HStack {
                                Text(mode.displayName)
                                if service.appRunMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HeaderPillLabel(
                        icon: service.appRunMode == .menuBarOnly ? "menubar.rectangle" : "macwindow",
                        text: service.appRunMode == .menuBarOnly ? "Menu Bar" : "App",
                        dotColor: nil
                    )
                }
                .menuStyle(.borderlessButton)
                .help("Switch between Full App Window or Menu Bar Only mode")

                // Theme Pack Switcher
                Menu {
                    ForEach(AppThemeMode.allCases) { mode in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                service.themeMode = mode
                            }
                        } label: {
                            HStack {
                                Text("\(mode.displayName) — \(mode.subtitle)")
                                if service.themeMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HeaderPillLabel(
                        icon: "paintpalette.fill",
                        text: themeShortLabel(service.themeMode),
                        dotColor: palette.accent
                    )
                }
                .menuStyle(.borderlessButton)
                .help("Switch between IZZ Signal Glass, Apple Liquid Glass, and Pure OLED themes")

                // Smart Folders Pill
                Button(action: onTapFolderRouting) {
                    HeaderPillLabel(
                        icon: "folder.badge.gearshape",
                        text: "Routes",
                        dotColor: service.folderRouting.smartRoutingEnabled ? palette.success : nil
                    )
                }
                .buttonStyle(.plain)
                .help("Configure per-quality folders (4K, 1080p, Audio, Thumbnails)")

                // Browser Extension Bridge Pill
                Button(action: onTapBrowserIntegration) {
                    HeaderPillLabel(
                        icon: "puzzlepiece.extension.fill",
                        text: "Connect",
                        dotColor: service.isBridgeListening ? palette.success : palette.warning
                    )
                }
                .buttonStyle(.plain)
                .help(
                    service.isBridgeListening
                        ? "Browser Extension Bridge Ready (127.0.0.1:\(service.bridgePort))"
                        : "Configure Browser Extension"
                )
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(palette.background.opacity(0.65))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)
        }
    }

    private func themeShortLabel(_ mode: AppThemeMode) -> String {
        switch mode {
        case .signalGlass: return "Signal Glass"
        case .appleGlass: return "Apple Glass"
        case .oledBlack: return "OLED"
        }
    }
}

private struct HeaderPillLabel: View {
    let icon: String
    let text: String
    let dotColor: Color?
    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        HStack(spacing: 5) {
            if let dotColor {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
            }
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(hoverBox.value ? palette.accent : palette.textSecondary)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(hoverBox.value ? palette.textPrimary : palette.textSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
            Capsule()
                .fill(hoverBox.value ? palette.cardElevated : palette.card)
        )
        .overlay(
            Capsule()
                .strokeBorder(hoverBox.value ? palette.accent.opacity(0.65) : palette.border, lineWidth: 1)
        )
        .onHover { hoverBox.value = $0 }
        .animation(.easeOut(duration: 0.14), value: hoverBox.value)
    }
}
