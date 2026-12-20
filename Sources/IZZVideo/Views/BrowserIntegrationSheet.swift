import IZZVideoCore
import SwiftUI

struct BrowserIntegrationSheet: View {
    @ObservedObject var service: YTDLPService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    @StateObject private var revealedPathBox = StateBox<String?>(nil)
    @StateObject private var copiedBookmarkletBox = StateBox(false)
    @StateObject private var copiedPathBox = StateBox(false)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.accent)
                        .frame(width: 34, height: 34)
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.accentForeground)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect Video — Browser Integration")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                    Text("Download silently into Menu Bar from YouTube, Instagram, X, TikTok & any site")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(palette.textMuted)
                }
                .buttonStyle(.plain)
            }

            bridgeStatusCard
            extensionSetupCard
            bookmarkletCard
        }
        .padding(16)
        .frame(width: 530)
        .background(GlassWindowBackdrop(palette: palette))
        .preferredColorScheme(.dark)
    }

    private var bridgeStatusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 7) {
                    Circle()
                        .fill(service.isBridgeListening ? palette.success : palette.warning)
                        .frame(width: 8, height: 8)
                    Text(
                        service.isBridgeListening
                            ? "Local Bridge Listening • 127.0.0.1:\(service.bridgePort)"
                            : (service.bridgeErrorMessage ?? "Bridge Starting…")
                    )
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.textPrimary)
                }

                Spacer()

                if service.bridgeRequestsCount > 0 {
                    Text("\(service.bridgeRequestsCount) connected")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accent))
                } else if !service.isBridgeListening {
                    Button("Restart") {
                        service.startBrowserBridge()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6).fill(palette.accent))
                }
            }

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            Toggle(isOn: $service.keepRunningInMenuBar) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Keep listening in Menu Bar when closed")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text("Allows zero-prompt Connect Video clicks from your browser anytime")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: $service.autoBringToFrontOnGrab) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Pop open main window when clicking Connect Video")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text("Keep OFF (recommended) to run silently & track % directly in top Menu Bar")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(12)
        .glassCard(cornerRadius: 12)
    }

    private var extensionSetupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CHROME / BRAVE / ARC / EDGE / HELIUM EXTENSION")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(palette.textMuted)
                Spacer()
                Text("Connect Video Bar + Right-Click")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accent)
            }

            VStack(alignment: .leading, spacing: 6) {
                StepRow(number: "1", text: "Click Reveal Extension Folder below (installs a permanent copy & copies its path).")
                StepRow(number: "2", text: "Open chrome://extensions (or brave://extensions, arc://extensions) & enable Developer mode.")
                StepRow(number: "3", text: "Click Load unpacked and select IZZVideo-BrowserExtension.")
            }

            if let revealedPath = revealedPathBox.value {
                Text(revealedPath)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.success)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.inputFill))
            }

            HStack(spacing: 8) {
                Button {
                    if let path = service.installAndRevealBrowserExtension() {
                        revealedPathBox.value = path
                        copiedPathBox.value = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                            copiedPathBox.value = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copiedPathBox.value ? "checkmark.circle.fill" : "folder.badge.plus")
                            .font(.system(size: 12.5, weight: .bold))
                        Text(copiedPathBox.value ? "Revealed & Path Copied!" : "Reveal Extension Folder")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.accent))
                }
                .buttonStyle(.plain)

                Spacer()

                Text("HLS (.m3u8) / MP4 sniffer + cookie sync")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 12)
    }

    private var bookmarkletCard: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Safari & Firefox Universal Bookmarklet")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                Text("Save as a browser bookmark to trigger izzvideo:// on any video page with zero extension.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.textSecondary)
            }

            Spacer()

            Button {
                service.copyBookmarkletToClipboard()
                copiedBookmarkletBox.value = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    copiedBookmarkletBox.value = false
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedBookmarkletBox.value ? "checkmark" : "bookmark.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(copiedBookmarkletBox.value ? "Copied!" : "Copy Bookmarklet")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(copiedBookmarkletBox.value ? palette.success : palette.textPrimary)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .hoverSurface(
                    normalBackground: palette.inputFill,
                    hoverBackground: palette.cardElevated,
                    normalBorder: palette.border,
                    hoverBorder: palette.borderHover,
                    cornerRadius: 8
                )
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .glassCard(cornerRadius: 12)
    }
}

private struct StepRow: View {
    let number: String
    let text: String
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(palette.accentForeground)
                .frame(width: 18, height: 18)
                .background(Circle().fill(palette.accent))

            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.textSecondary)
        }
    }
}
