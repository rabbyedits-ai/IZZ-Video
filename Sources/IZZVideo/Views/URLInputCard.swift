import IZZVideoCore
import SwiftUI

struct URLInputCard: View {
    @ObservedObject var service: YTDLPService
    @FocusState private var isURLFocused: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isURLFocused ? palette.accent : palette.textMuted)

                    TextField("Paste video link (YouTube, Instagram, X, TikTok, Vimeo, .m3u8)…", text: $service.urlInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textPrimary)
                        .focused($isURLFocused)
                        .disabled(service.stage.isActive)
                        .onChange(of: service.urlInput) { _, newValue in
                            service.handleURLTextChanged(newValue)
                        }
                        .onSubmit {
                            service.fetchInfo(force: true)
                        }

                    if !service.urlInput.isEmpty && !service.stage.isActive {
                        IconMicroButton(
                            systemName: "xmark.circle.fill",
                            helpText: "Clear URL"
                        ) {
                            service.clearURL()
                        }
                    }

                    IconMicroButton(
                        systemName: "doc.on.clipboard",
                        helpText: "Paste Link & Instant Preview"
                    ) {
                        service.pasteFromClipboardAndFetch()
                    }
                    .disabled(service.stage.isActive)
                }
                .padding(.horizontal, 11)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.inputFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            isURLFocused ? palette.accent : palette.border,
                            lineWidth: isURLFocused ? 1.35 : 1
                        )
                )

                FetchButton(
                    isFetching: service.isFetchingInfo,
                    isEnabled: service.canFetchInfo
                ) {
                    service.fetchInfo(force: true)
                }
            }

            HStack(spacing: 8) {
                Text("Instant preview on paste • Zero-click extension grab via Menu Bar")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.textMuted)

                Spacer()

                Button {
                    service.autoMonitorClipboard.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: service.autoMonitorClipboard ? "eye.fill" : "eye")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(service.autoMonitorClipboard ? "Clipboard Watch ON" : "Clipboard Watch")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(service.autoMonitorClipboard ? palette.accentForeground : palette.textSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule()
                            .fill(service.autoMonitorClipboard ? palette.accent : palette.inputFill)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(service.autoMonitorClipboard ? palette.accent : palette.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("Automatically detect & preview copied video links in the background")
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 13)
    }
}

private struct FetchButton: View {
    let isFetching: Bool
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isFetching {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.75)
                } else {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(isFetching ? "Fetching" : "Preview")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(isEnabled ? palette.textPrimary : palette.textMuted)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(hoverBox.value && isEnabled ? palette.cardElevated : palette.inputFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isEnabled
                            ? (hoverBox.value ? palette.accent : palette.borderHover)
                            : palette.border,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hoverBox.value = $0 }
        .animation(.easeOut(duration: 0.14), value: hoverBox.value)
    }
}

struct IconMicroButton: View {
    let systemName: String
    let helpText: String
    let action: () -> Void

    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hoverBox.value ? palette.textPrimary : palette.textSecondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hoverBox.value ? Color.white.opacity(0.10) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hoverBox.value = $0 }
        .animation(.easeOut(duration: 0.12), value: hoverBox.value)
    }
}
