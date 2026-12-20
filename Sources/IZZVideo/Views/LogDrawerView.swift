import IZZVideoCore
import SwiftUI

struct LogDrawerView: View {
    @ObservedObject var service: YTDLPService
    @Environment(\.palette) private var palette
    @StateObject private var tabBox = StateBox(0) // 0: History, 1: Engine Logs
    @StateObject private var copiedBox = StateBox(false)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        service.isLogDrawerOpen.toggle()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: service.isLogDrawerOpen ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.accent)

                        Text("History & Logs")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)

                        if !service.downloadHistory.isEmpty {
                            Text("\(service.downloadHistory.count) saved")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.textMuted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                if service.isLogDrawerOpen {
                    Picker("", selection: $tabBox.value) {
                        Text("History").tag(0)
                        Text("Engine Logs (\(service.logs.count))").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.mini)
                    .frame(width: 175)

                    if tabBox.value == 0 && !service.downloadHistory.isEmpty {
                        Button("Clear") {
                            service.clearHistory()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.textMuted)
                    } else if tabBox.value == 1 {
                        Button {
                            service.copyLogsToClipboard()
                            copiedBox.value = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                copiedBox.value = false
                            }
                        } label: {
                            Text(copiedBox.value ? "Copied" : "Copy")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(copiedBox.value ? palette.success : palette.textSecondary)
                        }
                        .buttonStyle(.plain)

                        Button("Clear") {
                            service.clearLogs()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.textMuted)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 34)

            if service.isLogDrawerOpen {
                Rectangle()
                    .fill(palette.border)
                    .frame(height: 1)

                if tabBox.value == 0 {
                    historyListView
                } else {
                    terminalLogsView
                }
            }
        }
        .glassCard(cornerRadius: 12)
    }

    private var historyListView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 5) {
                if service.downloadHistory.isEmpty {
                    Text("No completed downloads yet.")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textMuted)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(service.downloadHistory.prefix(20)) { item in
                        HStack(spacing: 8) {
                            Text(item.presetLabel)
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(palette.accentForeground)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accent))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.textPrimary)
                                    .lineLimit(1)
                                Text("\(item.platform) • \(item.routingLabel)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.textMuted)
                            }

                            Spacer()

                            Button {
                                service.revealHistoryItem(item)
                            } label: {
                                Label("Reveal", systemImage: "folder")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(palette.textSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(palette.cardElevated))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(palette.inputFill))
                    }
                }
            }
            .padding(9)
        }
        .frame(height: 145)
        .background(palette.terminalFill)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var terminalLogsView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    if service.logs.isEmpty {
                        Text("No logs yet. Paste a link to start.")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.textMuted)
                            .padding(.vertical, 10)
                    } else {
                        ForEach(service.logs) { entry in
                            Text(entry.message)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(colorForLogLevel(entry.level))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(entry.id)
                        }
                    }
                }
                .padding(10)
            }
            .frame(height: 145)
            .background(palette.terminalFill)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onChange(of: service.logs.last?.id) { _, lastId in
                if let lastId {
                    proxy.scrollTo(lastId, anchor: .bottom)
                }
            }
        }
    }

    private func colorForLogLevel(_ level: LogLevel) -> Color {
        switch level {
        case .command: return palette.accent
        case .info: return palette.textPrimary.opacity(0.88)
        case .progress: return palette.textSecondary
        case .warning: return palette.warning
        case .error: return palette.error
        }
    }
}
