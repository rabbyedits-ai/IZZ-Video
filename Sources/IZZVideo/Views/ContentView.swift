import IZZVideoCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var service: YTDLPService
    @Binding var isBrowserIntegrationSheetPresented: Bool
    @Binding var isFolderRoutingSheetPresented: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(
                service: service,
                onTapBrowserIntegration: { isBrowserIntegrationSheetPresented = true },
                onTapFolderRouting: { isFolderRoutingSheetPresented = true }
            )

            VStack(spacing: 11) {
                if !service.toolPaths.ytDlpAvailable || !service.toolPaths.ffmpegAvailable {
                    missingToolsBanner
                }

                URLInputCard(service: service)

                if service.metadata != nil || service.isFetchingInfo || service.fetchErrorMessage != nil {
                    VideoPreviewCard(service: service)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                ControlsCard(
                    service: service,
                    onTapConfigureFolders: { isFolderRoutingSheetPresented = true }
                )

                ProgressCard(service: service)

                LogDrawerView(service: service)

                CreatorFooterBar(
                    themeLabel: service.themeMode.displayName,
                    onTapInstagram: { service.openCreatorInstagram() }
                )
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .animation(.easeInOut(duration: 0.2), value: service.metadata != nil)
            .animation(.easeInOut(duration: 0.2), value: service.isFetchingInfo)
            .animation(.easeInOut(duration: 0.2), value: service.fetchErrorMessage != nil)
            .animation(.easeInOut(duration: 0.2), value: service.stage)
        }
        .frame(width: 656)
        .fixedSize(horizontal: false, vertical: true)
        .background(GlassWindowBackdrop(palette: palette))
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $isBrowserIntegrationSheetPresented) {
            BrowserIntegrationSheet(service: service)
                .environment(\.palette, palette)
        }
        .sheet(isPresented: $isFolderRoutingSheetPresented) {
            FolderRoutingSheet(service: service)
                .environment(\.palette, palette)
        }
    }

    private var missingToolsBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wrench.and.screwdriver.fill")
                .font(.system(size: 13))
                .foregroundStyle(palette.warning)
            Text(missingToolsMessage)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.textPrimary)
            Spacer()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.warning.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.warning.opacity(0.35), lineWidth: 1)
        )
    }

    private var missingToolsMessage: String {
        var missing: [String] = []
        if !service.toolPaths.ytDlpAvailable { missing.append("yt-dlp") }
        if !service.toolPaths.ffmpegAvailable { missing.append("ffmpeg") }
        return "Missing required binary: \(missing.joined(separator: ", "))"
    }
}

private struct CreatorFooterBar: View {
    let themeLabel: String
    let onTapInstagram: () -> Void
    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onTapInstagram) {
                HStack(spacing: 6) {
                    Text("by")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textMuted)

                    HStack(spacing: 4) {
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(hoverBox.value ? palette.accentForeground : palette.accent)
                        Text("@izzedits.ai")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(hoverBox.value ? palette.accentForeground : palette.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(hoverBox.value ? palette.accent : palette.card)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(hoverBox.value ? palette.accent : palette.border, lineWidth: 1)
                    )
                }
            }
            .buttonStyle(.plain)
            .onHover { hoverBox.value = $0 }
            .animation(.easeOut(duration: 0.14), value: hoverBox.value)
            .help("Open @izzedits.ai on Instagram")

            Spacer()

            Text("IZZ Video v2.0 • \(themeLabel) • Universal macOS")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(palette.textMuted)
        }
        .padding(.top, 2)
    }
}
