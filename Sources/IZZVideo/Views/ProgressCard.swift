import IZZVideoCore
import SwiftUI

struct ProgressCard: View {
    @ObservedObject var service: YTDLPService
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 10) {
            switch service.stage {
            case .idle:
                EmptyView()
            case .downloading:
                liveProgressView
            case .completed(let outputPath):
                completedBanner(outputPath: outputPath)
            case .cancelled:
                cancelledBanner
            case .failed(let message):
                failedBanner(message: message)
            }

            if !service.stage.isActive {
                PrimaryDownloadButton(
                    preset: service.selectedPreset,
                    routeTag: service.resolvedDestination.category.shortTag,
                    isTrimActive: service.customization.trimEnabled,
                    isEnabled: service.canStartDownload
                ) {
                    service.startDownload()
                }
            }

            if !service.downloadQueue.isEmpty {
                BrowserQueuePanel(
                    items: service.downloadQueue,
                    canStartNextNow: !service.stage.isActive,
                    onStartNext: { service.startNextQueuedItemNow() },
                    onRemove: { service.removeQueuedItem(id: $0) },
                    onClearAll: { service.clearQueue() }
                )
            }
        }
    }

    private var liveProgressView: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center) {
                HStack(spacing: 7) {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.75)

                    Text(service.progress.stageText)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                Text(service.progress.percentText)
                    .font(.system(size: 13.5, weight: .heavy, design: .monospaced))
                    .foregroundStyle(palette.accent)
            }

            SignalProgressBar(
                fraction: service.progress.fraction,
                isIndeterminate: service.progress.isIndeterminate
            )

            HStack(spacing: 12) {
                TelemetryBadge(label: "SPEED", value: service.progress.speedText)
                TelemetryBadge(label: "ETA", value: service.progress.etaText)
                if !service.progress.sizeText.isEmpty {
                    TelemetryBadge(label: "SIZE", value: service.progress.sizeText)
                }

                Spacer()

                Button {
                    service.cancelDownload()
                } label: {
                    Text("Cancel")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .hoverSurface(
                            normalBackground: palette.inputFill,
                            hoverBackground: palette.error.opacity(0.18),
                            normalBorder: palette.border,
                            hoverBorder: palette.error.opacity(0.45),
                            cornerRadius: 6
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 13, highlightBorder: palette.accent.opacity(0.55))
    }

    private func completedBanner(outputPath: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(palette.success)

            VStack(alignment: .leading, spacing: 2) {
                Text("Download Complete • \(service.resolvedDestination.category.shortTag)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(palette.textPrimary)

                Text(outputPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? service.displayOutputFolder)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            OpenFolderButton {
                service.openOutputFolder()
            }
        }
        .padding(11)
        .glassCard(cornerRadius: 12, highlightBorder: palette.success.opacity(0.42))
    }

    private var cancelledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "stop.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(palette.textSecondary)
            Text("Download cancelled")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glassCard(cornerRadius: 10)
    }

    private func failedBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "xmark.octagon.fill")
                .font(.system(size: 15))
                .foregroundStyle(palette.error)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text("Download Failed")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(11)
        .glassCard(cornerRadius: 12, highlightBorder: palette.error.opacity(0.45))
    }
}

struct PrimaryDownloadButton: View {
    let preset: FormatPreset
    let routeTag: String
    let isTrimActive: Bool
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isTrimActive ? "scissors" : "arrow.down.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                Text(isTrimActive ? "Download Trimmed \(preset.shortLabel)" : "Download \(preset.shortLabel)")
                    .font(.system(size: 13.5, weight: .heavy))
                Text("→ \(routeTag)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(isEnabled ? 0.16 : 0.08))
                    )
            }
            .foregroundStyle(isEnabled ? palette.accentForeground : palette.textMuted)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        isEnabled
                            ? (hoverBox.value ? palette.accentHover : palette.accent)
                            : palette.card
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isEnabled ? Color.white.opacity(hoverBox.value ? 0.28 : 0.14) : palette.border,
                        lineWidth: 1
                    )
            )
            .shadow(color: isEnabled ? palette.accent.opacity(hoverBox.value ? 0.42 : 0.24) : .clear, radius: 14, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hoverBox.value = $0 }
        .animation(.easeOut(duration: 0.14), value: hoverBox.value)
    }
}

struct SignalProgressBar: View {
    let fraction: Double
    let isIndeterminate: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let clamped = min(max(fraction, 0), 1)
            let fillWidth = isIndeterminate
                ? width * 0.34
                : max(clamped > 0 ? 12 : 0, width * clamped)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(palette.inputFill)
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.border, lineWidth: 0.75)
                    )

                if isIndeterminate {
                    TimelineView(.animation) { context in
                        let cycle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                        let travel = width + fillWidth
                        let xOffset = -fillWidth + travel * cycle

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [palette.accentPressed, palette.accent, palette.accentHover],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: fillWidth)
                            .offset(x: xOffset)
                    }
                    .clipShape(Capsule())
                } else {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [palette.accentPressed, palette.accent, palette.accentHover],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: fillWidth)
                        .shadow(color: palette.accent.opacity(0.45), radius: 6, y: 0)
                        .animation(.easeOut(duration: 0.2), value: fillWidth)
                }
            }
        }
        .frame(height: 8)
    }
}

private struct TelemetryBadge: View {
    let label: String
    let value: String
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(palette.textMuted)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.textPrimary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(palette.inputFill)
        )
    }
}

private struct OpenFolderButton: View {
    let action: () -> Void
    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 11.5))
                Text("Open Folder")
                    .font(.system(size: 11.5, weight: .bold))
            }
            .foregroundStyle(palette.accentForeground)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(hoverBox.value ? palette.accentHover : palette.accent)
            )
        }
        .buttonStyle(.plain)
        .onHover { hoverBox.value = $0 }
        .animation(.easeOut(duration: 0.14), value: hoverBox.value)
    }
}

private struct BrowserQueuePanel: View {
    let items: [QueuedGrabRequest]
    let canStartNextNow: Bool
    let onStartNext: () -> Void
    let onRemove: (UUID) -> Void
    let onClearAll: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "tray.full.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accent)
                    Text("QUEUE (\(items.count))")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.textSecondary)
                }

                Spacer()

                if canStartNextNow {
                    Button("Start Next", action: onStartNext)
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(palette.accent)
                }

                Button("Clear", action: onClearAll)
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.textMuted)
            }

            ForEach(items) { item in
                HStack(spacing: 8) {
                    Text(item.preset.shortLabel)
                        .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accent))

                    Text(item.pageTitle ?? item.url)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    Button {
                        onRemove(item.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(palette.textMuted)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(palette.inputFill)
                )
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 12)
    }
}
