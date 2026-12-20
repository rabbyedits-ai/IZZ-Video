import IZZVideoCore
import SwiftUI

struct FolderRoutingSheet: View {
    @ObservedObject var service: YTDLPService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.accent)
                        .frame(width: 34, height: 34)
                    Image(systemName: "folder.badge.gearshape")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.accentForeground)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Smart Output Folder Routing")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                    Text("Save 4K, 1080p, General Video, Audio & Thumbnails automatically to separate folders")
                        .font(.system(size: 11))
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

            HStack {
                Toggle(isOn: $service.folderRouting.smartRoutingEnabled) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Enable Per-Quality Smart Folder Routing")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                        Text("When turned off or a slot is blank, files go to your Default Folder below")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Spacer()

                Button {
                    service.setupOrganizedIZZFolders()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("Auto-Create IZZ Folders")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.accent))
                }
                .buttonStyle(.plain)
                .help("Creates ~/Downloads/IZZ Video/{4K Videos, 1080p Videos, Videos, Audio, Thumbnails}")
            }
            .padding(11)
            .glassCard(cornerRadius: 11)

            // Default fallback folder
            routeRow(
                icon: "folder.fill",
                title: "Default Fallback Folder",
                subtitle: "Used whenever a category slot is empty or Smart Routing is off",
                path: service.folderRouting.defaultFolder,
                onChoose: { service.chooseOutputFolder() },
                onOpen: { service.openOutputFolder() },
                onReset: nil
            )

            // Per-category route slots
            VStack(spacing: 8) {
                ForEach(FolderRoutingCategory.allCases) { category in
                    let custom = service.folderRouting.customPath(for: category)
                    routeRow(
                        icon: category.systemImage,
                        title: category.label,
                        subtitle: custom.isEmpty ? "Inheriting Default Folder" : "Custom route active",
                        path: custom.isEmpty ? service.folderRouting.defaultFolder : custom,
                        onChoose: { service.chooseFolder(for: category) },
                        onOpen: { service.openFolder(for: category) },
                        onReset: custom.isEmpty ? nil : { service.resetFolder(for: category) }
                    )
                }
            }
        }
        .padding(16)
        .frame(width: 560)
        .background(GlassWindowBackdrop(palette: palette))
        .preferredColorScheme(.dark)
    }

    private func routeRow(
        icon: String,
        title: String,
        subtitle: String,
        path: String,
        onChoose: @escaping () -> Void,
        onOpen: @escaping () -> Void,
        onReset: (() -> Void)?
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textMuted)
                }

                Text(YTDLPService.abbreviatedDisplayPath(path))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if let onReset {
                Button("Reset", action: onReset)
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.textMuted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
            }

            Button(action: onOpen) {
                Image(systemName: "arrow.up.forward.square")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 6).fill(palette.inputFill))
            }
            .buttonStyle(.plain)
            .help("Open Folder in Finder")

            Button("Choose…", action: onChoose)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7).fill(palette.cardElevated))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border, lineWidth: 1))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .glassCard(cornerRadius: 10)
    }
}
