import Observation
import SukunCore
import SwiftUI

enum DashboardSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case insights = "Insights"
    case exercises = "Exercise Library"
    case prayer = "Prayer First"
    case smartAudio = "Smart & Audio"
    case calendars = "Calendars & Presence"
    case general = "General"
    case about = "About"

    var id: String { rawValue }

    var localizationKey: String {
        switch self {
        case .overview: return "nav.overview"
        case .insights: return "nav.insights"
        case .exercises: return "nav.exercises"
        case .prayer: return "nav.prayerFirst"
        case .smartAudio: return "nav.soundPacing"
        case .calendars: return "nav.calendars"
        case .general: return "nav.general"
        case .about: return "nav.about"
        }
    }

    var sfSymbol: String {
        switch self {
        case .overview: return "sun.horizon.fill"
        case .insights: return "chart.bar.xaxis"
        case .exercises: return "figure.cooldown"
        case .prayer: return "moon.stars.fill"
        case .smartAudio: return "waveform.circle"
        case .calendars: return "calendar.badge.clock"
        case .general: return "slider.horizontal.3"
        case .about: return "info.circle"
        }
    }
}

@Observable
@MainActor
final class DashboardRouter {
    var selectedSection: DashboardSection = .overview
}

/// Dedicated, spacious macOS Settings & Wellness Dashboard window separated from the slim menu-bar popover.
struct SukunDashboardView: View {
    @Bindable var coordinator: AppCoordinator
    @Bindable var router: DashboardRouter
    var onReplayOnboarding: (() -> Void)? = nil

    var body: some View {
        NavigationSplitView {
            List(DashboardSection.allCases, selection: $router.selectedSection) { section in
                HStack(spacing: 6) {
                    Label(
                        coordinator.localization.t(section.localizationKey, fallback: section.rawValue),
                        systemImage: section.sfSymbol
                    )
                    .font(.system(size: 13, weight: .medium, design: .rounded))

                    Spacer(minLength: 4)

                    if section == .calendars && coordinator.integrations.needsCalendarAttention(preferences: coordinator.preferences) {
                        SukunStatusDot(color: .blue, size: 7, pulse: false)
                            .help(coordinator.localization.t("calendarBanner.sidebarHint", fallback: "Apple Calendar permission needed"))
                    } else if section == .about && coordinator.updates.availableUpdate != nil {
                        SukunStatusDot(color: .orange, size: 7, pulse: false)
                    }
                }
                .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 245)
        } detail: {
            Group {
                if router.selectedSection == .exercises {
                    ExerciseLibraryView(coordinator: coordinator)
                        .padding(20)
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 16) {
                            sectionContent
                        }
                        .frame(maxWidth: 680, alignment: .leading)
                        .padding(22)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 760, minHeight: 560)
        .environment(\.layoutDirection, coordinator.localization.layoutDirection)
        .id(coordinator.localization.layoutDirection)
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch router.selectedSection {
        case .overview:
            OverviewTabView(coordinator: coordinator) { target in
                router.selectedSection = target
            }
        case .insights:
            InsightsView(coordinator: coordinator)
        case .exercises:
            ExerciseLibraryView(coordinator: coordinator)
        case .prayer:
            PrayerFirstTabView(coordinator: coordinator)
        case .smartAudio:
            SmartAudioTabView(coordinator: coordinator)
        case .calendars:
            CalendarsTabView(coordinator: coordinator)
        case .general:
            GeneralSettingsTabView(coordinator: coordinator, onReplayOnboarding: onReplayOnboarding)
        case .about:
            AboutTabView(coordinator: coordinator)
        }
    }
}
