import IZZVideoCore
import SwiftUI

struct VideoPreviewCard: View {
    @ObservedObject var service: YTDLPService
    @Environment(\.palette) private var palette

    var body: some View {
        Group {
            if let error = service.fetchErrorMessage {
                errorBanner(error)
            } else if service.isFetchingInfo && service.metadata == nil {
                loadingSkeleton
            } else if let meta = service.metadata {
                metadataView(meta)
            }
        }
    }

    private func metadataView(_ meta: VideoMetadata) -> some View {
        let route = service.resolvedDestination
        return HStack(alignment: .top, spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let nsImage = service.thumbnailImage {
                        Image(nsImage: nsImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            palette.inputFill
                            Image(systemName: "play.rectangle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(palette.textMuted)
                        }
                    }
                }
                .frame(width: 156, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )

                HStack {
                    // 1-Click Save Thumbnail button directly on preview
                    Button {
                        service.downloadCurrentThumbnail()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: service.isDownloadingThumbnail ? "hourglass" : "photo.badge.arrow.down")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(service.thumbnailStatusMessage == "Thumbnail saved" ? "Saved ✓" : "Thumb")
                                .font(.system(size: 9.5, weight: .bold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accent))
                    }
                    .buttonStyle(.plain)
                    .disabled(!service.canDownloadThumbnail)
                    .help("Download high-resolution thumbnail JPG into \(service.folderRouting.resolvedThumbnailDirectory(fallbackVideoPath: route.path))")

                    Spacer()

                    Text(meta.durationDisplay)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(meta.isLive ? palette.accent : Color.black.opacity(0.80))
                        )
                }
                .padding(5)
                .frame(width: 156)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(meta.platform)
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accent))

                    if let resolution = meta.resolutionLabel {
                        metaBadge(resolution, highlight: true)
                    }

                    if let fps = meta.fps, fps >= 48 {
                        metaBadge("\(Int(fps.rounded()))fps", highlight: false)
                    }

                    if let codec = meta.videoCodec {
                        metaBadge(codec, highlight: false)
                    }

                    if let size = meta.estimatedFilesizeText {
                        metaBadge("~\(size)", highlight: false)
                    }

                    Spacer()

                    if service.isFetchingInfo {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }

                Text(meta.title)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 9) {
                    if let uploader = meta.uploader {
                        Label(uploader, systemImage: "person.crop.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                    }

                    if meta.chapterCount > 0 {
                        Label("\(meta.chapterCount) chapters", systemImage: "list.bullet.indent")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textMuted)
                    }

                    if !meta.subtitleLanguages.isEmpty {
                        Label("CC", systemImage: "captions.bubble")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textMuted)
                    }
                }

                // Live Smart Destination indicator
                HStack(spacing: 6) {
                    Image(systemName: route.category.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accent)
                    Text("Route: \(route.category.shortTag) → \(YTDLPService.abbreviatedDisplayPath(route.path))")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(11)
        .glassCard(cornerRadius: 13)
    }

    private func metaBadge(_ text: String, highlight: Bool) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(highlight ? palette.textPrimary : palette.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(highlight ? palette.accentSoft : Color.white.opacity(0.08))
            )
            .overlay(
                Capsule()
                    .strokeBorder(highlight ? palette.accent.opacity(0.45) : palette.border, lineWidth: 0.75)
            )
    }

    private var loadingSkeleton: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.inputFill)
                    .frame(width: 156, height: 88)
                ProgressView()
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Instant Preview Resolving…")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Text("Fetching title, thumbnail, resolutions, codecs & smart destination")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
        }
        .padding(11)
        .glassCard(cornerRadius: 13)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundStyle(palette.error)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text("Could Not Fetch Video Info")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            Button("Retry") {
                service.fetchInfo(force: true)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(palette.accentForeground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(palette.accent))
        }
        .padding(11)
        .glassCard(cornerRadius: 13, highlightBorder: palette.error.opacity(0.45))
    }
}
