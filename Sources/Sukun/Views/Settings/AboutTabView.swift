import SukunCore
import SwiftUI

/// Dedicated About, Software Updates & Keyboard Shortcuts view built with Atomic Design components.
struct AboutTabView: View {
    @Bindable var coordinator: AppCoordinator

    private var loc: LocalizationController { coordinator.localization }
    private var updates: UpdateCoordinator { coordinator.updates }

    private var installedVersionLabel: String {
        let base = "Sukun for macOS \(updates.currentVersion.description)"
        if let build = updates.currentBuild {
            return "\(base) (\(build))"
        }
        return base
    }

    private var shortcutRows: [(keys: String, description: String)] {
        [
            ("⌃⌥B", loc.t("general.shortcut", fallback: "Global shortcut — start or close break from anywhere")),
            ("Space", "\(loc.t("common.pause", fallback: "Pause")) / \(loc.t("common.resume", fallback: "Resume"))"),
            ("↩", loc.t("tray.breakCompleteTitle", fallback: "Complete break")),
            ("N", loc.t("tooltip.swap", fallback: "Try a different exercise")),
            ("S", "\(loc.t("hud.snooze", fallback: "Snooze")) · \(loc.t("hud.snooze5", fallback: "5 min"))"),
            ("B", loc.t("sound.cadence", fallback: "Switch breath cadence")),
            ("D", loc.t("prayerPage.showDhikr", fallback: "Toggle Dhikr card")),
            ("Z", "Next Dhikr"),
            ("M", "Mute / unmute break audio"),
            ("Esc", loc.t("tooltip.skipEsc", fallback: "Close overlay (Esc)"))
        ]
    }

    var body: some View {
        let activeLang = AppLanguages.info(for: loc.activeLanguageCode)

        VStack(alignment: .leading, spacing: SukunSpace.lg) {
            // Identity header
            SukunCard(accentColor: .orange) {
                HStack(alignment: .center, spacing: SukunSpace.md) {
                    Image(systemName: "figure.mind.and.body")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.orange)
                        .frame(width: 52, height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                                .fill(Color.orange.opacity(0.14))
                        )

                    VStack(alignment: .leading, spacing: SukunSpace.xxs) {
                        Text(loc.t("app.name", fallback: "Sukun"))
                            .font(SukunType.heroTitle)
                        Text(loc.t("about.tagline", fallback: "سكون — calm stillness in motion"))
                            .font(SukunType.body)
                            .foregroundStyle(.secondary)
                        SukunFlowLayout(spacing: SukunSpace.sm, lineSpacing: SukunSpace.xs) {
                            SukunBadge(
                                text: installedVersionLabel,
                                tint: .orange
                            )
                            SukunBadge(
                                text: activeLang.pickerLabel,
                                symbol: "globe",
                                tint: .teal
                            )
                        }
                        .padding(.top, 2)
                    }
                }
            }

            // Software Updates (GitHub Releases, zero-dependency, SHA-256 + Ed25519 verified)
            softwareUpdatesCard

            // What it does & On-device Apple FoundationModels
            SukunCard {
                SukunEyebrow(text: loc.t("about.whatItDoes", fallback: "WHAT IT DOES"))
                Text(loc.t("about.whatItDoesBody1", fallback: "Sukun watches for signs of a long unbroken sitting bout and offers a calm two-step break: a small floating card first, and an optional full-screen breathing overlay. It rotates body regions, respects flow, and never guilts a missed day."))
                    .font(SukunType.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(loc.t("about.whatItDoesBody2", fallback: "Prayer First adds Salah-aware scheduling with Vaktija.ba, Vaktija.eu, AlAdhan, or fully offline astronomical calculation, plus custom seasonal and sunrise-relative rules."))
                    .font(SukunType.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Native macOS SwiftUI + Liquid Glass architecture powered by Apple's on-device FoundationModels Break Coach with deterministic offline fallback.")
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Privacy
            SukunCard {
                SukunEyebrow(text: loc.t("about.privacy", fallback: "PRIVACY"))
                Text("Everything learned stays locally on your Mac in UserDefaults and macOS Keychain. Sukun never takes screenshots, never records audio, never inspects window titles, and never uploads usage telemetry. Prayer completions remain strictly private and local.")
                    .font(SukunType.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Network access happens only for optional prayer schedules, optional calendar integrations, or checking GitHub Releases for app updates (which you can disable above).")
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Keyboard Shortcuts
            SukunCard {
                SukunEyebrow(text: "KEYBOARD SHORTCUTS")
                VStack(alignment: .leading, spacing: SukunSpace.sm) {
                    ForEach(shortcutRows, id: \.keys) { row in
                        HStack(spacing: SukunSpace.md) {
                            SukunKeyCap(label: row.keys)
                                .frame(minWidth: 58, alignment: .leading)
                            Text(row.description)
                                .font(SukunType.body)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }

            // Clinical evidence defaults
            SukunCard {
                SukunEyebrow(text: loc.t("about.evidence", fallback: "EVIDENCE BEHIND THE DEFAULTS"))
                VStack(alignment: .leading, spacing: SukunSpace.xs) {
                    evidenceRow("30 min sitting interruption", "Diaz et al. (Annals of Internal Medicine) & Duran et al. (Columbia University 2023)")
                    evidenceRow("20-20-20 visual reset", "American Optometric Association — restores blink rate and relaxes ciliary muscles")
                    evidenceRow("Controlled slow-tempo pacing", "ACSM guidelines — 5s isometric cervical holds and slow 4s concentric/eccentric calf pumps")
                    evidenceRow("Cyclic sighing & 4-4-6 breath", "Balban et al. (Cell Reports Medicine, 2023) — extended exhale down-regulates autonomic stress")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Software Updates Card

    private var softwareUpdatesCard: some View {
        SukunCard(accentColor: updates.availableUpdate != nil ? .orange : nil) {
            HStack(alignment: .center) {
                SukunEyebrow(text: "SOFTWARE UPDATES")
                Spacer()
                if let update = updates.availableUpdate {
                    SukunBadge(text: "\(update.displayVersion) ready", symbol: "arrow.down.circle.fill", tint: .orange)
                }
            }

            SukunSettingRow(
                title: "Check for GitHub releases automatically",
                subtitle: "Quietly checks once every 24 hours and notifies you only outside calls, Focus mode, and active breaks."
            ) {
                Toggle("", isOn: coordinator.binding(\.autoCheckForUpdates))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            SukunDivider()

            updateStateBody

            if let reason = updates.installCapability.reason, updates.availableUpdate != nil {
                HStack(alignment: .top, spacing: SukunSpace.xs) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 12))
                        .padding(.top, 2)
                    Text(reason)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var updateStateBody: some View {
        switch updates.state {
        case .idle:
            HStack(spacing: SukunSpace.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Installed version: v\(updates.currentVersion.description)")
                        .font(SukunType.bodyMedium)
                    if let last = updates.lastCheckedDate {
                        Text("Last checked \(last.formatted(date: .abbreviated, time: .shortened))")
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Updates are delivered directly from GitHub Releases with SHA-256 verification.")
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Check for Updates") {
                    Task { await coordinator.checkForUpdatesNow() }
                }
                .buttonStyle(.bordered)
            }

        case .checking:
            HStack(spacing: SukunSpace.sm) {
                ProgressView()
                    .controlSize(.small)
                Text("Checking GitHub Releases…")
                    .font(SukunType.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }

        case .upToDate(let checkedAt):
            HStack(spacing: SukunSpace.sm) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 16))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sukun is up to date (v\(updates.currentVersion.description))")
                        .font(SukunType.bodyMedium)
                    Text("Checked \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check Again") {
                    Task { await coordinator.checkForUpdatesNow() }
                }
                .buttonStyle(.bordered)
            }

        case .available(let update):
            VStack(alignment: .leading, spacing: SukunSpace.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Sukun \(update.displayVersion) is available")
                        .font(SukunType.cardTitle)
                    Text("(current: v\(updates.currentVersion.description))")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let bytes = update.fileSizeBytes, bytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !update.releaseNotes.isEmpty {
                    ScrollView(.vertical) {
                        Text(update.releaseNotes)
                            .font(SukunType.caption)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 130)
                    .padding(SukunSpace.sm)
                    .background(
                        RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                    )
                }

                HStack(spacing: SukunSpace.sm) {
                    if updates.installCapability.canInstallInPlace {
                        Button("Download & Install") {
                            Task { await updates.downloadAndInstallAvailableUpdate(autoRelaunch: false) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    } else {
                        Button("Download from GitHub") {
                            updates.openReleasePage()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    }

                    Button("Release Notes") {
                        updates.openReleasePage()
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button("Skip Version") {
                        updates.skipAvailableUpdate()
                    }
                    .buttonStyle(.plain)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                }

                if updates.installCapability.canInstallInPlace {
                    Text("Community open-source build: macOS may ask to re-confirm Calendar or Focus permissions once after updating.")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

        case .downloading(let update, let progress):
            VStack(alignment: .leading, spacing: SukunSpace.xs) {
                HStack {
                    Text("Downloading Sukun \(update.displayVersion)…")
                        .font(SukunType.bodyMedium)
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                    .tint(.orange)
            }

        case .verifying(let update):
            HStack(spacing: SukunSpace.sm) {
                ProgressView()
                    .controlSize(.small)
                Text("Verifying cryptographic checksum & signature for \(update.displayVersion)…")
                    .font(SukunType.body)
                    .foregroundStyle(.secondary)
            }

        case .installing(let update):
            HStack(spacing: SukunSpace.sm) {
                ProgressView()
                    .controlSize(.small)
                Text("Installing Sukun \(update.displayVersion) atomically…")
                    .font(SukunType.body)
                    .foregroundStyle(.secondary)
            }

        case .readyToRelaunch(let update):
            HStack(spacing: SukunSpace.sm) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 18))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sukun \(update.displayVersion) is installed and ready")
                        .font(SukunType.bodyMedium)
                    Text("Restart Sukun to switch to the new version.")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Restart & Apply") {
                    updates.relaunchUpdatedApp()
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }

        case .failed(let message):
            VStack(alignment: .leading, spacing: SukunSpace.xs) {
                HStack(alignment: .top, spacing: SukunSpace.xs) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    Text(message)
                        .font(SukunType.caption)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: SukunSpace.sm) {
                    Button("Try Again") {
                        Task { await coordinator.checkForUpdatesNow() }
                    }
                    .buttonStyle(.bordered)
                    Button("Open GitHub Releases") {
                        updates.openReleasePage()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func evidenceRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(SukunType.cardTitle)
                .foregroundStyle(.primary)
            Text(detail)
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
