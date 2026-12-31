import AppKit
import DarkMatterCore
import SwiftUI

/// Small, non-intrusive update prompt anchored to the top-trailing corner of the window.
struct UpdateBannerView: View {
    @EnvironmentObject private var updates: UpdateManager
    @Environment(\.palette) private var palette

    var body: some View {
        if updates.showUpdateBanner {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: iconName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(iconColor)
                        .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.textSecondary)
                        }
                    }
                    Spacer(minLength: 8)
                    if updates.phase != .downloading && updates.phase != .verifying && updates.phase != .installing {
                        Button {
                            updates.dismissBanner()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textSecondary)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(palette.hoverFill))
                        }
                        .buttonStyle(.plain)
                        .help("Dismiss")
                        .accessibilityLabel("Dismiss update")
                    }
                }

                switch updates.phase {
                case .available:
            if let release = updates.availableRelease {
                Text(release.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)

                if updates.isHomebrewManaged {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Managed by Homebrew. Update with:")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.textSecondary)
                        HStack(spacing: 6) {
                            Text(updates.homebrewUpgradeCommand)
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.textPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                                .textSelection(.enabled)
                            Button(updates.copiedHomebrewCommand ? "Copied" : "Copy Command") {
                                updates.copyHomebrewUpgradeCommand()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .tint(palette.accent)
                            .foregroundStyle(palette.onAccent)
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Button {
                            updates.downloadButtonTapped()
                        } label: {
                            Label("Download & Install", systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(palette.accent)
                        .foregroundStyle(palette.onAccent)
                        .disabled(!updates.canDownload)
                    }
                }

                HStack(spacing: 8) {
                    Button("Later") { updates.dismissBanner() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Skip Version") { updates.skipCurrentVersion() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                        .help("Don't notify me about \(release.version)")
                }
            }
        case .downloading:
                    VStack(alignment: .leading, spacing: 5) {
                        ProgressView(value: max(0.01, updates.downloadProgress))
                            .progressViewStyle(.linear)
                            .tint(palette.accent)
                        Text("Downloading \(updates.availableRelease?.version ?? "update")… \(Int(updates.downloadProgress * 100))%")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textSecondary)
                    }
                case .verifying:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Verifying update…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.textSecondary)
                    }
                case .installing:
                    Text("Installing update — Dark Matter will reopen automatically.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                case .failed(let message):
                    Text(message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.mention)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button("Retry") { updates.retry() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .tint(palette.accent)
                            .foregroundStyle(palette.onAccent)
                        Button("Later") { updates.dismissBanner() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                case .checking:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Checking for updates…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.textSecondary)
                    }
                case .upToDate:
                    Text("Dark Matter v\(AppInfo.version) is the latest version.")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                    Button("OK") { updates.dismissBanner() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                case .idle:
                    EmptyView()
                }
            }
            .padding(14)
            .frame(width: 372, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(palette.panelBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.shadow, radius: 18, y: 8)
            .padding(14)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .contain)
        }
    }

    private var title: String {
        switch updates.phase {
        case .available:
            if let release = updates.availableRelease { return "Dark Matter \(release.version) is available" }
            return "Update available"
        case .downloading: return "Downloading update"
        case .verifying: return "Verifying update"
        case .installing: return "Installing update"
        case .failed: return "Update failed"
        case .checking: return "Checking for updates"
        case .upToDate: return "You're up to date"
        case .idle: return "Dark Matter"
        }
    }

    private var subtitle: String? {
        switch updates.phase {
        case .available:
            guard let release = updates.availableRelease else { return nil }
            return release.displayName == release.version ? "Version \(release.version)" : release.displayName
        case .failed:
            return "You can retry the download safely."
        case .upToDate:
            return "Current version v\(AppInfo.version)"
        default:
            return nil
        }
    }

    private var iconName: String {
        switch updates.phase {
        case .failed: return "exclamationmark.triangle.fill"
        case .upToDate: return "checkmark.circle.fill"
        case .available, .downloading, .verifying, .installing, .checking: return "arrow.down.circle.fill"
        case .idle: return "arrow.down.circle"
        }
    }

    private var iconColor: Color {
        switch updates.phase {
        case .failed: return palette.mention
        case .upToDate: return palette.online
        default: return palette.accent
        }
    }
}

/// Changelog sheet shown automatically after a successful update & relaunch, and reusable from About.
struct UpdateChangelogView: View {
    @EnvironmentObject private var updates: UpdateManager
    @Environment(\.palette) private var palette

    private var release: UpdateRelease? {
        updates.whatsNewRelease ?? updates.lastChangelog
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.accentSoft))
                VStack(alignment: .leading, spacing: 3) {
                    Text("What's New in Dark Matter")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    if let release {
                        Text("Version \(release.version)")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.accentText)
                    }
                }
                Spacer()
            }

            Rectangle().fill(palette.separator).frame(height: 1)

            ScrollView {
                if let release {
                    changelogContent(notes(for: release))
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textPrimary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("You're running the latest version of Dark Matter.")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .frame(maxHeight: 280)

            HStack(spacing: 10) {
                if let release {
                    Link(destination: release.htmlURL) {
                        Label("Open Release Notes", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Spacer()
                Button("Done") {
                    updates.showWhatsNew = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(palette.accent)
                .foregroundStyle(palette.onAccent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520, height: 430)
        .background(palette.threadBackground)
        .preferredColorScheme(palette.preferredColorScheme)
    }

    @ViewBuilder
    private func changelogContent(_ body: String) -> some View {
        let lines = body.components(separatedBy: .newlines)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, rawLine in
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                if line.isEmpty {
                    Spacer().frame(height: 2)
                } else if line.hasPrefix("### ") {
                    Text(String(line.dropFirst(4)))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                } else if line.hasPrefix("## ") {
                    Text(String(line.dropFirst(3)))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.accentText)
                        .padding(.top, 4)
                } else if line.hasPrefix("# ") {
                    Text(String(line.dropFirst(2)))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.accentText)
                        .padding(.top, 4)
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle()
                            .fill(palette.accent)
                            .frame(width: 5, height: 5)
                        Text(String(line.dropFirst(2)))
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(line)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    private func notes(for release: UpdateRelease) -> String {
        let body = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? release.summary : body
    }
}
