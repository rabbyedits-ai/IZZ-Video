import IZZVideoCore
import SwiftUI

struct ControlsCard: View {
    @ObservedObject var service: YTDLPService
    let onTapConfigureFolders: () -> Void
    @Environment(\.palette) private var palette
    @StateObject private var proToolsExpandedBox = StateBox(false)

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        let route = service.resolvedDestination

        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("CREATOR EXPORT PRESET")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.textMuted)
                    Spacer()

                    Menu {
                        ForEach(FormatPreset.allCases) { preset in
                            Button {
                                service.selectedPreset = preset
                            } label: {
                                HStack {
                                    Text("\(preset.title) (\(preset.badgeText))")
                                    if service.selectedPreset == preset {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("All Formats")
                                .font(.system(size: 10, weight: .semibold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .foregroundStyle(palette.accent)
                    }
                    .menuStyle(.borderlessButton)
                }

                LazyVGrid(columns: columns, spacing: 7) {
                    ForEach(FormatPreset.primaryQuickPresets) { preset in
                        PresetTile(
                            preset: preset,
                            isSelected: service.selectedPreset == preset,
                            isDisabled: service.stage.isActive
                        ) {
                            withAnimation(.easeOut(duration: 0.14)) {
                                service.selectedPreset = preset
                            }
                        }
                    }
                }
            }

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("COOKIES")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.textMuted)

                    Menu {
                        ForEach(CookieBrowser.allCases) { browser in
                            Button {
                                service.cookieBrowser = browser
                                if browser == .cookiesFile && !service.hasValidCookiesFile {
                                    service.chooseCookiesFile()
                                }
                            } label: {
                                HStack {
                                    Text(browser == .chrome ? "Chrome (Default)" : browser.displayName)
                                    if service.cookieBrowser == browser {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "shield.checkered")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(service.cookieBrowser == .none ? palette.textMuted : palette.accent)
                            Text(service.cookieBrowser.displayName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.textMuted)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .hoverSurface(
                            normalBackground: palette.inputFill,
                            hoverBackground: palette.cardElevated,
                            normalBorder: palette.border,
                            hoverBorder: palette.borderHover,
                            cornerRadius: 8,
                            isEnabled: !service.stage.isActive
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .disabled(service.stage.isActive)
                    .help(service.cookieBrowser.helperText)
                }
                .frame(width: 145)

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("DESTINATION (\(route.category.shortTag.uppercased()))")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(route.isCustomRoute ? palette.accent : palette.textMuted)
                        Spacer()
                        Button(action: onTapConfigureFolders) {
                            Text("Configure 4K / 1080p / Audio…")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accent)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: service.isExternalVolumeOutput ? "externaldrive.fill" : route.category.systemImage)
                                .font(.system(size: 11.5))
                                .foregroundStyle(service.isOutputFolderAvailable ? palette.accent : palette.warning)

                            Text(service.displayOutputFolder)
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(palette.inputFill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(palette.border, lineWidth: 1)
                        )
                        .help(service.activeOutputFolderPath)

                        Button {
                            service.chooseFolder(for: route.category)
                        } label: {
                            Text("Set…")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(service.stage.isActive ? palette.textMuted : palette.textPrimary)
                                .padding(.horizontal, 10)
                                .frame(height: 32)
                                .hoverSurface(
                                    normalBackground: palette.inputFill,
                                    hoverBackground: palette.cardElevated,
                                    normalBorder: palette.border,
                                    hoverBorder: palette.borderHover,
                                    cornerRadius: 8,
                                    isEnabled: !service.stage.isActive
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(service.stage.isActive)
                        .help("Choose folder specifically for \(route.category.label)")

                        IconMicroButton(
                            systemName: "arrow.up.forward.square",
                            helpText: "Open Target Folder in Finder"
                        ) {
                            service.openOutputFolder()
                        }
                        .frame(width: 32, height: 32)
                        .hoverSurface(
                            normalBackground: palette.inputFill,
                            hoverBackground: palette.cardElevated,
                            normalBorder: palette.border,
                            hoverBorder: palette.borderHover,
                            cornerRadius: 8
                        )
                    }
                }
            }

            // Expandable Creator Pro Tools: Trim, SponsorBlock, Subtitles, Thumbnails, Threads, Templates
            creatorToolsDisclosure

            if let extensionCookiesSummary = service.extensionCookiesSummary {
                statusStrip(
                    icon: "puzzlepiece.extension.fill",
                    color: palette.success,
                    text: "Synced live cookies from \(extensionCookiesSummary)",
                    actionTitle: "Clear",
                    action: { service.clearExtensionCookies() }
                )
            } else if service.cookieBrowser == .cookiesFile {
                statusStrip(
                    icon: "doc.text.fill",
                    color: service.hasValidCookiesFile ? palette.accent : palette.warning,
                    text: service.displayCookiesFileName,
                    actionTitle: "Choose cookies.txt…",
                    action: { service.chooseCookiesFile() }
                )
            }

            if let fallbackNotice = service.cookieFallbackNotice {
                statusStrip(
                    icon: "info.circle.fill",
                    color: palette.warning,
                    text: fallbackNotice,
                    actionTitle: "Full Disk Access",
                    action: { service.openFullDiskAccessSettings() }
                )
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 13)
    }

    private var creatorToolsDisclosure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    proToolsExpandedBox.value.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: proToolsExpandedBox.value ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text("CREATOR PRO TOOLS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.textSecondary)

                    activeToolSummaryBadges

                    Spacer()

                    Text(proToolsExpandedBox.value ? "Hide" : "Trim • SponsorBlock • Subs • Speed")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textMuted)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.inputFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            if proToolsExpandedBox.value {
                VStack(alignment: .leading, spacing: 9) {
                    // Row 1: Clip Range Trimmer
                    HStack(spacing: 8) {
                        Toggle(isOn: $service.customization.trimEnabled) {
                            Label("Trim Clip", systemImage: "scissors")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .disabled(service.stage.isActive)

                        TextField("00:00", text: $service.customization.trimStart)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.textPrimary)
                            .padding(.horizontal, 7)
                            .frame(width: 68, height: 24)
                            .background(RoundedRectangle(cornerRadius: 5).fill(palette.cardElevated))
                            .disabled(!service.customization.trimEnabled || service.stage.isActive)

                        Text("→")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.textMuted)

                        TextField("01:30", text: $service.customization.trimEnd)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.textPrimary)
                            .padding(.horizontal, 7)
                            .frame(width: 68, height: 24)
                            .background(RoundedRectangle(cornerRadius: 5).fill(palette.cardElevated))
                            .disabled(!service.customization.trimEnabled || service.stage.isActive)

                        Toggle("Exact Cut", isOn: $service.customization.forceKeyframeCut)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textSecondary)
                            .disabled(!service.customization.trimEnabled || service.stage.isActive)
                            .help("Re-encodes keyframes cleanly at exact trim timestamps (--force-keyframes-at-cuts)")

                        Spacer()
                    }

                    // Row 2: SponsorBlock & Subtitles
                    HStack(spacing: 10) {
                        HStack(spacing: 5) {
                            Text("SponsorBlock:")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.textMuted)
                            Picker("", selection: $service.customization.sponsorBlock) {
                                ForEach(SponsorBlockMode.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .disabled(service.stage.isActive)
                        }

                        HStack(spacing: 5) {
                            Text("Subtitles:")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.textMuted)
                            Picker("", selection: $service.customization.subtitles) {
                                ForEach(SubtitleMode.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .disabled(service.stage.isActive)
                        }

                        Spacer()
                    }

                    // Row 3: Chapters, Metadata, Auto-Save Thumbnail, Concurrent Connections
                    HStack(spacing: 12) {
                        Toggle("Chapters", isOn: $service.customization.embedChapters)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textSecondary)

                        Toggle("Metadata", isOn: $service.customization.embedMetadata)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textSecondary)

                        Toggle("Save Thumb JPG", isOn: $service.customization.alsoSaveThumbnail)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textSecondary)

                        Spacer()

                        HStack(spacing: 4) {
                            Text("Streams:")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.textMuted)
                            Stepper("\(service.customization.concurrentFragments)x", value: $service.customization.concurrentFragments, in: 1...16)
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .controlSize(.small)
                        }
                    }

                    // Row 4: Filename Template & yt-dlp Updater
                    HStack(spacing: 8) {
                        Text("Filename:")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.textMuted)

                        Picker("", selection: $service.customization.filenameTemplatePreset) {
                            ForEach(FilenameTemplatePreset.allCases) { preset in
                                Text(preset.displayName).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)

                        if service.customization.filenameTemplatePreset == .custom {
                            TextField("%(title)s.%(ext)s", text: $service.customization.customFilenameTemplate)
                                .textFieldStyle(.plain)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(palette.textPrimary)
                                .padding(.horizontal, 7)
                                .frame(height: 22)
                                .background(RoundedRectangle(cornerRadius: 5).fill(palette.cardElevated))
                        }

                        Spacer()

                        Button {
                            service.updateYtDlpEngine()
                        } label: {
                            HStack(spacing: 4) {
                                if service.isUpdatingYtDlp {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 9.5, weight: .semibold))
                                }
                                Text(service.ytDlpVersionText.map { "yt-dlp \($0)" } ?? "Update yt-dlp")
                                    .font(.system(size: 10, design: .monospaced))
                            }
                            .foregroundStyle(palette.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(palette.cardElevated))
                        }
                        .buttonStyle(.plain)
                        .disabled(service.isUpdatingYtDlp)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.inputFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
            }
        }
    }

    @ViewBuilder
    private var activeToolSummaryBadges: some View {
        HStack(spacing: 4) {
            if service.customization.trimEnabled {
                miniChip("TRIM")
            }
            if service.customization.sponsorBlock != .off {
                miniChip("SB")
            }
            if service.customization.subtitles != .off {
                miniChip("SRT")
            }
            if service.customization.alsoSaveThumbnail {
                miniChip("THUMB")
            }
        }
    }

    private func miniChip(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
            .foregroundStyle(palette.accentForeground)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(palette.accent))
    }

    private func statusStrip(
        icon: String,
        color: Color,
        text: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button(actionTitle, action: action)
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.09)))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(color.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(color.opacity(0.30), lineWidth: 1)
        )
    }
}

private struct PresetTile: View {
    let preset: FormatPreset
    let isSelected: Bool
    let isDisabled: Bool
    let action: () -> Void

    @Environment(\.palette) private var palette
    @StateObject private var hoverBox = StateBox(false)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? palette.accent : Color.white.opacity(0.07))
                        .frame(width: 26, height: 26)

                    Image(systemName: preset.systemImage)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.textSecondary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(preset.shortLabel)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)

                    Text(preset.badgeText)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isSelected ? palette.accent : palette.textMuted)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent.opacity(0.14)
                            : (hoverBox.value && !isDisabled ? palette.cardElevated : palette.inputFill)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? palette.accent
                            : (hoverBox.value && !isDisabled ? palette.borderHover : palette.border),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hoverBox.value = $0 }
        .animation(.easeOut(duration: 0.14), value: hoverBox.value)
        .help(preset.subtitle)
    }
}
