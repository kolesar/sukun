import Observation
import SukunCore
import SwiftUI

enum DashboardSection: String, CaseIterable, Identifiable {
    case insights = "Insights"
    case general = "General"
    case prayer = "Prayer First"
    case smartAudio = "Smart & Audio"
    case calendars = "Calendars & Presence"
    case exercises = "Exercise Library"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .insights: return "chart.bar.xaxis"
        case .general: return "slider.horizontal.3"
        case .prayer: return "moon.stars.fill"
        case .smartAudio: return "waveform.circle"
        case .calendars: return "calendar.badge.clock"
        case .exercises: return "figure.cooldown"
        }
    }
}

@Observable
@MainActor
final class DashboardRouter {
    var selectedSection: DashboardSection = .general
}

/// Dedicated, spacious macOS Settings & Wellness Dashboard window separated from the slim menu-bar popover.
struct SukunDashboardView: View {
    @Bindable var coordinator: AppCoordinator
    @Bindable var router: DashboardRouter
    var onReplayOnboarding: (() -> Void)? = nil

    var body: some View {
        NavigationSplitView {
            List(DashboardSection.allCases, selection: $router.selectedSection) { section in
                Label(section.rawValue, systemImage: section.sfSymbol)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 185, ideal: 205, max: 230)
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
                        .frame(maxWidth: 660, alignment: .leading)
                        .padding(22)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 740, minHeight: 540)
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch router.selectedSection {
        case .insights:
            InsightsView(coordinator: coordinator)
        case .general:
            GeneralSettingsTabView(coordinator: coordinator, onReplayOnboarding: onReplayOnboarding)
        case .prayer:
            PrayerFirstTabView(coordinator: coordinator)
        case .smartAudio:
            SmartAudioTabView(coordinator: coordinator)
        case .calendars:
            CalendarsTabView(coordinator: coordinator)
        case .exercises:
            ExerciseLibraryView(coordinator: coordinator)
        }
    }
}
