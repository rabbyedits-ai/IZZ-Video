import AppKit
import IZZVideoCore
import SwiftUI

struct MenuBarControllerView: View {
    @ObservedObject var service: YTDLPService
    let palette: ThemePalette
    let onOpenMainWindow: () -> Void
    let onOpenBrowserSetup: () -> Void
    let onOpenFolderRouting: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerRow

            if service.stage.isActive {
                activeProgressPanel
            } else if case .completed(let outPath) = service.stage {
                completedBanner(outputPath: outPath)
            } else if case .failed(let message) = service.stage {
                failedBanner(message: message)
            }

            quickURLBar

            if let meta = service.metadata {
                miniPreviewRow(meta)
            }

            quickPresetAndRoutingRow

            if !service.downloadQueue.isEmpty {
                queueSummaryBar
            }

            footerActionsRow
        }
        .padding(13)
        .frame(width: 390)
        .background(GlassWindowBackdrop(palette: palette))
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            if let logo = BrandAssets.logoImage {
                Image(nsImage: logo)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text("IZZ Video")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.textPrimary)

                    Text("2.0")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accent))
                }

                Text(
                    service.isBridgeListening
                        ? "Bridge Live • 127.0.0.1:\(service.bridgePort)"
                        : "Bridge Offline"
                )
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(service.isBridgeListening ? palette.success : palette.warning)
            }

            Spacer()

            Picker("", selection: $service.appRunMode) {
                Text("Window").tag(AppRunMode.windowAndMenuBar)
                Text("Menu Bar").tag(AppRunMode.menuBarOnly)
            }
            .pickerStyle(.segmented)
            .frame(width: 128)
            .controlSize(.mini)
            .help("Run as full App Window or live exclusively in the Menu Bar")
        }
    }

    private var activeProgressPanel: some View {
        let title = service.metadata?.title ?? service.urlInput
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.7)
                    Text(service.progress.stageText)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                }
                Spacer()
                Text(service.progress.percentText)
                    .font(.system(size: 13, weight: .heavy, design: .monospaced))
                    .foregroundStyle(palette.accent)
            }

            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }

            SignalProgressBar(
                fraction: service.progress.fraction,
                isIndeterminate: service.progress.isIndeterminate
            )

            HStack(spacing: 10) {
                Text(service.progress.speedText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.textPrimary)
                Text("ETA \(service.progress.etaText)")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.textSecondary)
                Spacer()
                Button("Cancel") {
                    service.cancelDownload()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.error)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(palette.error.opacity(0.14)))
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 11, highlightBorder: palette.accent.opacity(0.55))
    }

    private func completedBanner(outputPath: String?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(palette.success)
            VStack(alignment: .leading, spacing: 1) {
                Text("Saved to \(service.resolvedDestination.category.shortTag)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                if let outputPath {
                    Text(URL(fileURLWithPath: outputPath).lastPathComponent)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer()
            Button("Reveal") {
                service.openOutputFolder()
            }
            .buttonStyle(.plain)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundStyle(palette.accentForeground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(palette.accent))
        }
        .padding(9)
        .glassCard(cornerRadius: 10, highlightBorder: palette.success.opacity(0.4))
    }

    private func failedBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(palette.error)
            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(2)
            Spacer()
        }
        .padding(9)
        .glassCard(cornerRadius: 10, highlightBorder: palette.error.opacity(0.45))
    }

    private var quickURLBar: some View {
        HStack(spacing: 6) {
            TextField("Paste video URL for instant preview…", text: $service.urlInput)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.textPrimary)
                .disabled(service.stage.isActive)
                .onChange(of: service.urlInput) { _, newValue in
                    service.handleURLTextChanged(newValue)
                }
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.inputFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )

            Button {
                service.pasteFromClipboardAndFetch()
            } label: {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Paste URL & Fetch Info")
            .disabled(service.stage.isActive)

            Button {
                service.startDownload()
            } label: {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(service.canStartDownload ? palette.accentForeground : palette.textMuted)
                    .frame(width: 32, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(service.canStartDownload ? palette.accent : palette.card)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!service.canStartDownload)
            .help("Download Now")
        }
    }

    private func miniPreviewRow(_ meta: VideoMetadata) -> some View {
        HStack(spacing: 9) {
            if let img = service.thumbnailImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 72, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(meta.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(meta.platform)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.accent)
                    if let res = meta.resolutionLabel {
                        Text(res)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(palette.textSecondary)
                    }
                    Text(meta.durationDisplay)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(palette.textMuted)
                }
            }
            Spacer(minLength: 0)
            Button {
                service.downloadCurrentThumbnail()
            } label: {
                Image(systemName: "photo.badge.arrow.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.inputFill))
            }
            .buttonStyle(.plain)
            .help("Save Thumbnail JPG")
            .disabled(!service.canDownloadThumbnail)
        }
        .padding(8)
        .glassCard(cornerRadius: 10)
    }

    private var quickPresetAndRoutingRow: some View {
        let route = service.resolvedDestination
        return HStack(spacing: 7) {
            Menu {
                ForEach(FormatPreset.allCases) { preset in
                    Button {
                        service.selectedPreset = preset
                    } label: {
                        HStack {
                            Text(preset.title)
                            if service.selectedPreset == preset {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: service.selectedPreset.systemImage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.accent)
                    Text(service.selectedPreset.shortLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5))
                        .foregroundStyle(palette.textMuted)
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(palette.card))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)

            Button(action: onOpenFolderRouting) {
                HStack(spacing: 5) {
                    Image(systemName: route.category.systemImage)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.accent)
                    Text("→ \(route.category.shortTag)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "folder.badge.gearshape")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textMuted)
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(palette.card))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Configure per-quality folders: \(route.path)")
        }
    }

    private var queueSummaryBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "tray.full.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(palette.accent)
            Text("\(service.downloadQueue.count) queued")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.textPrimary)
            Spacer()
            if !service.stage.isActive {
                Button("Start Next") {
                    service.startNextQueuedItemNow()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(palette.accentForeground)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(palette.accent))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassCard(cornerRadius: 9)
    }

    private var footerActionsRow: some View {
        HStack(spacing: 6) {
            Button(action: onOpenMainWindow) {
                HStack(spacing: 5) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 11))
                    Text("Open App Window")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(palette.accentForeground)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(palette.accent))
            }
            .buttonStyle(.plain)

            Button(action: onOpenBrowserSetup) {
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Browser Extension (Connect Video)")

            Button {
                service.openOutputFolder()
            } label: {
                Image(systemName: "folder.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Open Output Folder")

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.textMuted)
            .padding(.horizontal, 8)
            .frame(height: 28)
        }
    }
}
