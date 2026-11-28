import SukunCore
import SwiftUI

struct PrayerFirstTabView: View {
    @Bindable var coordinator: AppCoordinator

    @State private var vaktijaFilter: String = ""
    @State private var vaktijaEUFilter: String = ""
    @State private var vaktijaEUCountryFilter: String = ""
    @State private var citySearchQuery: String = ""
    @State private var selectedCustomPrayer: PrayerName = .dhuhr

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            modeSection
            locationAndSourceSection
            dailyTimesSection
            CustomPrayerRulesSection(coordinator: coordinator, selectedCustomPrayer: $selectedCustomPrayer)
            smartAlertsSection
            dhikrSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            await coordinator.prayer.loadVaktijaLocationsIfNeeded()
        }
    }

    // MARK: - Sections

    private var modeSection: some View {
        GroupBox("Prayer First Mode") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(
                    "Enable Prayer First schedule & smart reminders",
                    isOn: coordinator.binding(\.prayer.isEnabled)
                )
                .font(.system(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)

                Text("Prioritizes obligatory prayer windows ahead of desk stretches using official Takvim/astronomical times and context-aware delivery.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Button("Bosnian Jamaat Preset") {
                        coordinator.updatePreferences { $0.prayer.applyPreset(.bosnianJamaat) }
                    }
                    .font(.system(size: 10.5))
                    .lineLimit(1)
                    .buttonStyle(.bordered)
                    .help("Sets Dhuhr to 13:30 summer / 12:30 winter (clamped to Takvim) and Fajr to 30 min before sunrise")

                    Button("Official Takvim Only") {
                        coordinator.updatePreferences { $0.prayer.applyPreset(.standardOfficial) }
                    }
                    .font(.system(size: 10.5))
                    .lineLimit(1)
                    .buttonStyle(.bordered)

                    Spacer(minLength: 4)

                    Button {
                        Task { await coordinator.refreshPrayerScheduleNow() }
                    } label: {
                        if coordinator.prayer.isRefreshingSchedule {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11))
                        }
                    }
                    .buttonStyle(.bordered)
                    .help("Refresh prayer times now")
                }

                if let statusMsg = coordinator.prayer.statusMessage {
                    Text(statusMsg)
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(.teal)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    private var locationAndSourceSection: some View {
        GroupBox("Location & Schedule Source") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Source", selection: coordinator.binding(\.prayer.source)) {
                    ForEach(PrayerScheduleSource.allCases, id: \.self) { src in
                        Text(src.displayName).tag(src)
                    }
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)

                switch coordinator.preferences.prayer.source {
                case .vaktijaBA:
                    vaktijaBAPicker
                case .vaktijaEU:
                    vaktijaEUPicker
                case .alAdhan, .offlineAstronomical:
                    globalCityPicker
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var vaktijaBAPicker: some View {
        TextField("Filter BiH & Sandžak cities (117 locations)...", text: $vaktijaFilter)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11))

        Picker("City", selection: Binding(
            get: { coordinator.preferences.prayer.vaktijaLocationID },
            set: { newID in
                let matchName = coordinator.prayer.vaktijaLocations.first(where: { $0.id == newID })?.name
                    ?? coordinator.preferences.prayer.vaktijaLocationName
                coordinator.updatePreferences { prefs in
                    prefs.prayer.vaktijaLocationID = newID
                    prefs.prayer.vaktijaLocationName = matchName
                    prefs.prayer.cityName = matchName
                    prefs.prayer.timeZoneIdentifier = "Europe/Sarajevo"
                }
            }
        )) {
            ForEach(filteredVaktijaLocations) { loc in
                Text(loc.name).tag(loc.id)
            }
        }
        .font(.system(size: 12))
    }

    @ViewBuilder
    private var vaktijaEUPicker: some View {
        Picker("Country", selection: $vaktijaEUCountryFilter) {
            Text("All Countries (\(vaktijaEUCountryOptions.count))").tag("")
            ForEach(vaktijaEUCountryOptions, id: \.code) { item in
                Text("\(item.name) (\(item.code))").tag(item.code)
            }
        }
        .font(.system(size: 12))

        TextField("Search European cities (e.g. Wien, München, Zürich)...", text: $vaktijaEUFilter)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11))

        let matches = filteredVaktijaEULocations
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(matches) { loc in
                    let isSelected = loc.id == coordinator.preferences.prayer.vaktijaEULocationID
                    Button(loc.displayLabel) {
                        coordinator.selectVaktijaEULocation(loc)
                    }
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .buttonStyle(.borderedProminent)
                    .tint(isSelected ? .teal : .gray.opacity(0.25))
                    .foregroundStyle(isSelected ? .white : .primary)
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()

        if matches.isEmpty {
            Text("No matching European cities found. Try another spelling or clear the country filter.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        HStack(spacing: 8) {
            Text("Selected: \(coordinator.preferences.prayer.vaktijaEULocationName) (\(coordinator.preferences.prayer.vaktijaEUCountryCode)) · \(coordinator.preferences.prayer.timeZoneIdentifier)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if coordinator.prayer.isLoadingVaktijaEULocations {
                ProgressView().controlSize(.small)
            } else {
                Text("\(coordinator.prayer.vaktijaEULocations.count) cities")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .fixedSize()
            }
        }
        .onAppear {
            if coordinator.prayer.vaktijaEULocations.count <= PrayerTimesService.fallbackEuropeanLocations.count {
                Task { await coordinator.prayer.loadVaktijaEULocationsIfNeeded() }
            }
        }
    }

    @ViewBuilder
    private var globalCityPicker: some View {
        HStack(spacing: 6) {
            TextField("Search global city (e.g. Vienna, Munich, London)...", text: $citySearchQuery)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))
                .onSubmit {
                    Task { await coordinator.prayer.searchGlobalCities(query: citySearchQuery) }
                }

            Button("Search") {
                Task { await coordinator.prayer.searchGlobalCities(query: citySearchQuery) }
            }
            .font(.system(size: 11))
            .buttonStyle(.bordered)
            .disabled(coordinator.prayer.isSearchingCities)
        }

        if !coordinator.prayer.citySearchResults.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(coordinator.prayer.citySearchResults.prefix(6)) { city in
                        Button(city.displayLabel) {
                            coordinator.updatePreferences { prefs in
                                prefs.prayer.cityName = city.name
                                prefs.prayer.countryName = city.country
                                prefs.prayer.latitude = city.latitude
                                prefs.prayer.longitude = city.longitude
                                if let tz = city.timeZoneIdentifier, !tz.isEmpty {
                                    prefs.prayer.timeZoneIdentifier = tz
                                }
                            }
                        }
                        .font(.system(size: 10.5))
                        .lineLimit(1)
                        .buttonStyle(.bordered)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
        }

        Text(
            String(
                format: "%@, %@ (%.2f, %.2f · %@)",
                coordinator.preferences.prayer.cityName,
                coordinator.preferences.prayer.countryName,
                coordinator.preferences.prayer.latitude,
                coordinator.preferences.prayer.longitude,
                coordinator.preferences.prayer.timeZoneIdentifier
            )
        )
        .font(.system(size: 10.5, design: .monospaced))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.middle)

        Picker("Calculation", selection: coordinator.binding(\.prayer.calculationMethod)) {
            ForEach(PrayerCalculationMethod.allCases, id: \.self) { method in
                Text(method.displayName).tag(method)
            }
        }
        .font(.system(size: 11.5))

        Picker("Asr School", selection: coordinator.binding(\.prayer.asrSchool)) {
            ForEach(AsrJuristicSchool.allCases, id: \.self) { school in
                Text(school.displayName).tag(school)
            }
        }
        .font(.system(size: 11.5))

        Picker("High Latitude", selection: coordinator.binding(\.prayer.highLatitudeRule)) {
            ForEach(HighLatitudeRule.allCases, id: \.self) { rule in
                Text(rule.displayName).tag(rule)
            }
        }
        .font(.system(size: 11.5))
    }

    private var dailyTimesSection: some View {
        GroupBox("Today's Prayer Times") {
            VStack(alignment: .leading, spacing: 6) {
                if let schedule = coordinator.prayer.todaySchedule {
                    ForEach(schedule.entries) { entry in
                        let isCurrent = coordinator.prayer.status.currentWindow?.prayer == entry.prayer
                        let isNext = coordinator.prayer.status.nextPrayer?.prayer == entry.prayer
                        let isCompleted = coordinator.prayer.status.completedPrayersToday.contains(entry.prayer)

                        HStack(spacing: 8) {
                            if entry.prayer.isObligatoryPrayer {
                                Button {
                                    coordinator.togglePrayerCompleted(entry.prayer)
                                } label: {
                                    Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 13))
                                        .foregroundStyle(isCompleted ? .green : .secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Toggle prayed status for today")
                                .accessibilityLabel("Toggle \(entry.prayer.displayName) prayed status")
                                .accessibilityValue(isCompleted ? "Prayed" : "Not prayed")
                            } else {
                                Image(systemName: "sunrise.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.orange.opacity(0.8))
                                    .frame(width: 13)
                            }

                            Text(entry.prayer.displayName)
                                .font(.system(size: 12, weight: (isCurrent || isNext) ? .semibold : .regular))
                                .foregroundStyle(isCompleted ? .secondary : .primary)

                            if isCurrent {
                                Text("ACTIVE")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(.teal.opacity(0.2)))
                                    .foregroundStyle(.teal)
                            } else if isNext {
                                Text("NEXT")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(.orange.opacity(0.2)))
                                    .foregroundStyle(.orange)
                            }

                            Spacer()

                            if entry.isCustomized {
                                VStack(alignment: .trailing, spacing: 0) {
                                    Text(SettingsFormatters.prayerClock(entry.effectiveTime, preferences: coordinator.preferences.prayer))
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(entry.wasClampedToValidWindow ? .orange : .teal)
                                    Text(
                                        entry.wasClampedToValidWindow
                                            ? "Clamped to Takvim"
                                            : "Takvim \(SettingsFormatters.prayerClock(entry.officialStart, preferences: coordinator.preferences.prayer))"
                                    )
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                }
                            } else {
                                Text(SettingsFormatters.prayerClock(entry.effectiveTime, preferences: coordinator.preferences.prayer))
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(isCompleted ? .secondary : .primary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } else {
                    HStack {
                        Text("Prayer schedule not loaded yet.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Load Now") {
                            Task { await coordinator.refreshPrayerScheduleNow() }
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var smartAlertsSection: some View {
        GroupBox("Smart & Adaptive Prayer Alerts") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Pre-prayer reminder")
                        .font(.system(size: 12))
                    Spacer()
                    Stepper(
                        coordinator.preferences.prayer.prePrayerReminderMinutes == 0
                            ? "Off"
                            : "\(coordinator.preferences.prayer.prePrayerReminderMinutes) min before",
                        value: coordinator.binding(\.prayer.prePrayerReminderMinutes),
                        in: 0...45,
                        step: 5
                    )
                    .font(.system(size: 11.5, design: .monospaced))
                }

                Toggle(
                    "Smart timing (wait for typing pause & sense calls)",
                    isOn: coordinator.binding(\.prayer.smartAdaptiveNotifications)
                )
                .font(.system(size: 12))

                if coordinator.preferences.prayer.smartAdaptiveNotifications {
                    Toggle(
                        "Quiet banner in meetings until window closes soon",
                        isOn: coordinator.binding(\.prayer.quietDuringMeetingsUntilUrgent)
                    )
                    .font(.system(size: 12))

                    HStack {
                        Text("Urgent closing alert")
                            .font(.system(size: 12))
                        Spacer()
                        Stepper(
                            "\(coordinator.preferences.prayer.urgentWindowEndingMinutes) min left",
                            value: coordinator.binding(\.prayer.urgentWindowEndingMinutes),
                            in: 5...45,
                            step: 5
                        )
                        .font(.system(size: 11.5, design: .monospaced))
                    }
                }

                HStack {
                    Text("Defer stretches before prayer")
                        .font(.system(size: 12))
                    Spacer()
                    Stepper(
                        coordinator.preferences.prayer.deferStretchMinutesBeforePrayer == 0
                            ? "Off"
                            : "\(coordinator.preferences.prayer.deferStretchMinutesBeforePrayer) min",
                        value: coordinator.binding(\.prayer.deferStretchMinutesBeforePrayer),
                        in: 0...15,
                        step: 1
                    )
                    .font(.system(size: 11.5, design: .monospaced))
                }

                Toggle("Play serene prayer chime", isOn: coordinator.binding(\.prayer.playPrayerChime))
                    .font(.system(size: 12))

                HStack {
                    Spacer()
                    Button("Preview Prayer Alert") {
                        coordinator.previewPrayerAlert()
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    private var dhikrSection: some View {
        GroupBox("Dhikr During Stretch Breaks") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(
                    "Show optional Dhikr card on stretch overlay",
                    isOn: coordinator.binding(\.prayer.showDhikrInStretchOverlay)
                )
                .font(.system(size: 12))

                Picker("Translation", selection: coordinator.binding(\.prayer.dhikrLanguage)) {
                    ForEach(DhikrLanguage.allCases, id: \.self) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .font(.system(size: 11.5))

                Picker("Selection", selection: coordinator.binding(\.prayer.dhikrRotationMode)) {
                    ForEach(DhikrRotationMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .font(.system(size: 11.5))

                let previewDhikr = DhikrLibrary.items[0]
                VStack(alignment: .leading, spacing: 4) {
                    Text(previewDhikr.arabic)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .environment(\.layoutDirection, .rightToLeft)
                    Text(previewDhikr.transliteration)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.teal)
                    if let tr = previewDhikr.translation(for: coordinator.preferences.prayer.dhikrLanguage) {
                        Text(tr)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.45)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    // MARK: - Search & Filter Helpers

    private var filteredVaktijaLocations: [VaktijaLocation] {
        let all = coordinator.prayer.vaktijaLocations
        let trimmed = vaktijaFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        let selectedID = coordinator.preferences.prayer.vaktijaLocationID
        let filtered = all.filter {
            $0.id == selectedID || $0.name.localizedCaseInsensitiveContains(trimmed)
        }
        return filtered.isEmpty ? all : filtered
    }

    private var vaktijaEUCountryOptions: [(code: String, name: String)] {
        var seen: [String: String] = [:]
        for loc in coordinator.prayer.vaktijaEULocations where !loc.countryCode.isEmpty {
            if seen[loc.countryCode] == nil {
                seen[loc.countryCode] = loc.displayCountryName
            }
        }
        return seen
            .map { (code: $0.key, name: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filteredVaktijaEULocations: [VaktijaEULocation] {
        var results = PrayerTimesService.searchVaktijaEULocations(
            coordinator.prayer.vaktijaEULocations,
            query: vaktijaEUFilter,
            countryCode: vaktijaEUCountryFilter.isEmpty ? nil : vaktijaEUCountryFilter,
            limit: 30
        )
        let selectedID = coordinator.preferences.prayer.vaktijaEULocationID
        if vaktijaEUFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           vaktijaEUCountryFilter.isEmpty,
           let selected = coordinator.prayer.vaktijaEULocations.first(where: { $0.id == selectedID }),
           !results.contains(where: { $0.id == selectedID }) {
            results.insert(selected, at: 0)
        }
        return results
    }
}

private struct CustomPrayerRulesSection: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var selectedCustomPrayer: PrayerName

    private var currentRule: PrayerCustomRule {
        coordinator.preferences.prayer.customRule(for: selectedCustomPrayer)
    }

    private func updateRule(_ mutate: (inout PrayerCustomRule) -> Void) {
        var updated = currentRule
        mutate(&updated)
        coordinator.updatePreferences { $0.prayer.setCustomRule(updated, for: selectedCustomPrayer) }
    }

    var body: some View {
        let allowedModes: [PrayerRuleMode] = selectedCustomPrayer == .fajr
            ? PrayerRuleMode.allCases
            : PrayerRuleMode.allCases.filter { $0 != .beforeSunrise }

        GroupBox("Custom Per-Prayer Scheduling") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Prayer", selection: $selectedCustomPrayer) {
                    ForEach(PrayerName.obligatoryPrayers) { prayer in
                        Text(prayer.displayName).tag(prayer)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Rule", selection: Binding(
                    get: { currentRule.mode },
                    set: { newMode in
                        var updated = currentRule
                        updated.mode = newMode
                        if newMode == .seasonalFixed && selectedCustomPrayer == .dhuhr && currentRule.mode == .standard {
                            updated = .bosnianDhuhrDefault()
                        } else if newMode == .beforeSunrise && selectedCustomPrayer == .fajr && currentRule.mode == .standard {
                            updated = .fajrBeforeSunriseDefault()
                        }
                        coordinator.updatePreferences { $0.prayer.setCustomRule(updated, for: selectedCustomPrayer) }
                    }
                )) {
                    ForEach(allowedModes, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .font(.system(size: 11.5))

                switch currentRule.mode {
                case .standard:
                    Text("Uses official Takvim / astronomical start time automatically.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)

                case .seasonalFixed:
                    seasonalClockRow(
                        title: "Summer (DST)",
                        hour: Binding(get: { currentRule.summerHour }, set: { h in updateRule { $0.summerHour = h } }),
                        minute: Binding(get: { currentRule.summerMinute }, set: { m in updateRule { $0.summerMinute = m } })
                    )
                    seasonalClockRow(
                        title: "Winter (Standard)",
                        hour: Binding(get: { currentRule.winterHour }, set: { h in updateRule { $0.winterHour = h } }),
                        minute: Binding(get: { currentRule.winterMinute }, set: { m in updateRule { $0.winterMinute = m } })
                    )

                case .beforeSunrise:
                    HStack {
                        Text("Before Sunrise")
                            .font(.system(size: 12))
                        Spacer()
                        Stepper(
                            "\(currentRule.minutesBeforeSunrise) min",
                            value: Binding(get: { currentRule.minutesBeforeSunrise }, set: { m in updateRule { $0.minutesBeforeSunrise = m } }),
                            in: 10...90,
                            step: 5
                        )
                        .font(.system(size: 11.5, design: .monospaced))
                    }

                case .offsetMinutes:
                    HStack {
                        Text("Minute offset")
                            .font(.system(size: 12))
                        Spacer()
                        Stepper(
                            currentRule.offsetMinutes >= 0 ? "+\(currentRule.offsetMinutes) min" : "\(currentRule.offsetMinutes) min",
                            value: Binding(get: { currentRule.offsetMinutes }, set: { m in updateRule { $0.offsetMinutes = m } }),
                            in: -60...60,
                            step: 1
                        )
                        .font(.system(size: 11.5, design: .monospaced))
                    }
                }

                if currentRule.mode != .standard {
                    Toggle("Never earlier than official Takvim start", isOn: Binding(
                        get: { currentRule.clampToEarliestValid },
                        set: { c in updateRule { $0.clampToEarliestValid = c } }
                    ))
                    .font(.system(size: 11))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    private func seasonalClockRow(title: String, hour: Binding<Int>, minute: Binding<Int>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11.5))
            Spacer()
            Picker("Hour", selection: hour) {
                ForEach(0..<24, id: \.self) { h in
                    Text(String(format: "%02d", h)).tag(h)
                }
            }
            .labelsHidden()
            .frame(width: 56)
            Text(":")
            Picker("Minute", selection: minute) {
                ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { m in
                    Text(String(format: "%02d", m)).tag(m)
                }
            }
            .labelsHidden()
            .frame(width: 56)
        }
    }
}
