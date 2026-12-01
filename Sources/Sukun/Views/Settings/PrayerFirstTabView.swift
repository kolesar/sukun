import SukunCore
import SwiftUI

struct PrayerFirstTabView: View {
    @Bindable var coordinator: AppCoordinator

    @State private var vaktijaFilter: String = ""
    @State private var vaktijaEUFilter: String = ""
    @State private var vaktijaEUCountryFilter: String = ""
    @State private var citySearchQuery: String = ""
    @State private var selectedCustomPrayer: PrayerName = .dhuhr
    @State private var previewDhikrIndex: Int = 0

    private var loc: LocalizationController { coordinator.localization }

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.lg) {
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
        SukunCard(accentColor: coordinator.preferences.prayer.isEnabled ? .teal : nil) {
            SukunEyebrow(text: loc.t("prayerPage.eyebrow", fallback: "PRAYER FIRST"), color: .teal)

            Toggle(
                loc.t("onboarding.enablePrayer", fallback: "Enable Prayer First schedule & smart reminders"),
                isOn: coordinator.binding(\.prayer.isEnabled)
            )
            .font(SukunType.bodyMedium)
            .fixedSize(horizontal: false, vertical: true)

            Text(loc.t("prayerPage.body", fallback: "Prioritizes obligatory prayer windows ahead of desk stretches using official Takvim/astronomical times and context-aware delivery."))
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SukunFlowLayout(spacing: SukunSpace.sm, lineSpacing: SukunSpace.sm) {
                Button(loc.t("prayerPreset.bosnianJamaat", fallback: "Jamaat Preset (Dhuhr 13:30/12:30, Fajr -30m)")) {
                    coordinator.updatePreferences { $0.prayer.applyPreset(.bosnianJamaat) }
                }
                .font(SukunType.captionMedium)
                .buttonStyle(.bordered)
                .help("Sets Dhuhr to 13:30 summer / 12:30 winter (clamped to Takvim) and Fajr to 30 min before sunrise")

                Button(loc.t("prayerPreset.standardOfficial", fallback: "Official Takvim Only")) {
                    coordinator.updatePreferences { $0.prayer.applyPreset(.standardOfficial) }
                }
                .font(SukunType.captionMedium)
                .buttonStyle(.bordered)

                Button {
                    Task { await coordinator.refreshPrayerScheduleNow() }
                } label: {
                    if coordinator.prayer.isRefreshingSchedule {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(loc.t("prayerPage.refreshTimes", fallback: "Refresh times"), systemImage: "arrow.clockwise")
                            .font(SukunType.captionMedium)
                    }
                }
                .buttonStyle(.bordered)
                .help(loc.t("prayerPage.refreshTimes", fallback: "Refresh prayer times now"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let statusMsg = coordinator.prayer.statusMessage {
                Text(statusMsg)
                    .font(SukunType.captionMedium)
                    .foregroundStyle(.teal)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var locationAndSourceSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("prayerPage.sourceLocation", fallback: "SOURCE & LOCATION"))

            Picker(loc.t("prayerPage.provider", fallback: "Provider"), selection: coordinator.binding(\.prayer.source)) {
                ForEach(PrayerScheduleSource.allCases, id: \.self) { src in
                    Text(ContentText.prayerSource(src)).tag(src)
                }
            }
            .font(SukunType.body)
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
    }

    @ViewBuilder
    private var vaktijaBAPicker: some View {
        TextField("Search BiH & Sandžak cities (e.g. Siroki Brijeg, Bihac, Tesanj, Sarajevo)…", text: $vaktijaFilter)
            .textFieldStyle(.roundedBorder)
            .font(SukunType.callout)

        let matches = filteredVaktijaLocations
        Picker(loc.t("onboarding.city", fallback: "City"), selection: Binding(
            get: { coordinator.preferences.prayer.vaktijaLocationID },
            set: { newID in
                if let matched = coordinator.prayer.vaktijaLocations.first(where: { $0.id == newID })
                    ?? VaktijaBAProvider.fallbackLocations.first(where: { $0.id == newID }) {
                    coordinator.selectVaktijaLocation(matched)
                }
            }
        )) {
            ForEach(matches) { city in
                Text(city.name).tag(city.id)
            }
        }
        .font(SukunType.body)

        HStack(spacing: SukunSpace.sm) {
            Text(loc.f(
                "dialogs.locationVaktijaId",
                coordinator.preferences.prayer.vaktijaLocationID,
                fallback: "Vaktija.ba #\(coordinator.preferences.prayer.vaktijaLocationID)"
            ))
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.secondary)
            Text("·")
                .foregroundStyle(.secondary)
            Text(String(
                format: "%.2f, %.2f · %@",
                coordinator.preferences.prayer.latitude,
                coordinator.preferences.prayer.longitude,
                coordinator.preferences.prayer.timeZoneIdentifier
            ))
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private var vaktijaEUPicker: some View {
        Picker("Country", selection: $vaktijaEUCountryFilter) {
            Text("All Countries (\(vaktijaEUCountryOptions.count))").tag("")
            ForEach(vaktijaEUCountryOptions, id: \.code) { item in
                Text("\(item.name) (\(item.code))").tag(item.code)
            }
        }
        .font(SukunType.body)

        TextField("Search European cities (e.g. Wien, Munchen, Zurich, Bec)…", text: $vaktijaEUFilter)
            .textFieldStyle(.roundedBorder)
            .font(SukunType.callout)

        let matches = filteredVaktijaEULocations
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(matches) { city in
                    let isSelected = city.id == coordinator.preferences.prayer.vaktijaEULocationID
                    Button(city.displayLabel) {
                        coordinator.selectVaktijaEULocation(city)
                    }
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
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
            Text(loc.t("dialogs.locationNoMatch", fallback: "No matching European cities found. Try another spelling or clear the country filter."))
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        HStack(spacing: 8) {
            Text("\(coordinator.preferences.prayer.vaktijaEULocationName) (\(coordinator.preferences.prayer.vaktijaEUCountryCode)) · \(coordinator.preferences.prayer.timeZoneIdentifier)")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if coordinator.prayer.isLoadingVaktijaEULocations {
                ProgressView().controlSize(.small)
            } else {
                Text("\(coordinator.prayer.vaktijaEULocations.count)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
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
            TextField("Search global city (e.g. Vienna, Munich, London)…", text: $citySearchQuery)
                .textFieldStyle(.roundedBorder)
                .font(SukunType.callout)
                .onSubmit {
                    Task { await coordinator.prayer.searchGlobalCities(query: citySearchQuery) }
                }

            Button(loc.t("common.search", fallback: "Search")) {
                Task { await coordinator.prayer.searchGlobalCities(query: citySearchQuery) }
            }
            .font(SukunType.captionMedium)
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
                        .font(SukunType.captionMedium)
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
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.middle)

        Picker(loc.t("prayerPage.method", fallback: "Calculation method"), selection: coordinator.binding(\.prayer.calculationMethod)) {
            ForEach(PrayerCalculationMethod.allCases, id: \.self) { method in
                Text(ContentText.prayerMethod(method)).tag(method)
            }
        }
        .font(SukunType.body)

        Picker(loc.t("prayerPage.asrSchool", fallback: "Asr school"), selection: coordinator.binding(\.prayer.asrSchool)) {
            ForEach(AsrJuristicSchool.allCases, id: \.self) { school in
                Text(ContentText.asrSchool(school)).tag(school)
            }
        }
        .font(SukunType.body)

        Picker(loc.t("prayerPage.highLatitude", fallback: "High latitude"), selection: coordinator.binding(\.prayer.highLatitudeRule)) {
            ForEach(HighLatitudeRule.allCases, id: \.self) { rule in
                Text(ContentText.highLatitude(rule)).tag(rule)
            }
        }
        .font(SukunType.body)
    }

    private var dailyTimesSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("prayerPage.today", fallback: "TODAY"))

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
                                    .font(.system(size: 14))
                                    .foregroundStyle(isCompleted ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Toggle prayed status for today")
                            .accessibilityLabel("Toggle \(ContentText.prayerName(entry.prayer)) prayed status")
                            .accessibilityValue(isCompleted ? "Prayed" : "Not prayed")
                        } else {
                            Image(systemName: "sunrise.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.orange.opacity(0.85))
                                .frame(width: 14)
                        }

                        Text(ContentText.prayerName(entry.prayer))
                            .font(.system(size: 13, weight: (isCurrent || isNext) ? .semibold : .regular))
                            .foregroundStyle(isCompleted ? .secondary : .primary)

                        if isCurrent {
                            SukunBadge(text: loc.t("prayerPage.badgeActive", fallback: "ACTIVE"), tint: .teal)
                        } else if isNext {
                            SukunBadge(text: loc.t("prayerPage.badgeNext", fallback: "NEXT"), tint: .orange)
                        }

                        Spacer()

                        if entry.isCustomized {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(SettingsFormatters.prayerClock(entry.effectiveTime, preferences: coordinator.preferences.prayer))
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(entry.wasClampedToValidWindow ? .orange : .teal)
                                Text(
                                    entry.wasClampedToValidWindow
                                        ? "Clamped to Takvim"
                                        : "Takvim \(SettingsFormatters.prayerClock(entry.officialStart, preferences: coordinator.preferences.prayer))"
                                )
                                .font(SukunType.caption)
                                .foregroundStyle(.secondary)
                            }
                        } else {
                            Text(SettingsFormatters.prayerClock(entry.effectiveTime, preferences: coordinator.preferences.prayer))
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(isCompleted ? .secondary : .primary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else {
                HStack {
                    Text(loc.t("common.noScheduleCached", fallback: "Prayer schedule not loaded yet."))
                        .font(SukunType.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(loc.t("common.refresh", fallback: "Refresh")) {
                        Task { await coordinator.refreshPrayerScheduleNow() }
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var smartAlertsSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("prayerPage.alerts", fallback: "ALERTS & COURTESY"))

            HStack {
                Text(loc.t("prayerPage.preReminder", fallback: "Pre-prayer reminder"))
                    .font(SukunType.body)
                Spacer()
                Stepper(
                    coordinator.preferences.prayer.prePrayerReminderMinutes == 0
                        ? loc.t("calendars.valueOff", fallback: "Off")
                        : loc.f("prayerPage.minutesShort", coordinator.preferences.prayer.prePrayerReminderMinutes, fallback: "\(coordinator.preferences.prayer.prePrayerReminderMinutes) min"),
                    value: coordinator.binding(\.prayer.prePrayerReminderMinutes),
                    in: 0...45,
                    step: 5
                )
                .font(.system(size: 12.5, design: .monospaced))
            }

            Toggle(
                loc.t("prayerPage.adaptive", fallback: "Adaptive timing"),
                isOn: coordinator.binding(\.prayer.smartAdaptiveNotifications)
            )
            .font(SukunType.body)

            if coordinator.preferences.prayer.smartAdaptiveNotifications {
                Toggle(
                    loc.t("prayerPage.adaptiveSub", fallback: "Wait for an input lull, and stay quiet mid-call."),
                    isOn: coordinator.binding(\.prayer.quietDuringMeetingsUntilUrgent)
                )
                .font(SukunType.body)

                HStack {
                    Text(loc.t("prayerPage.urgent", fallback: "Urgent window closing"))
                        .font(SukunType.body)
                    Spacer()
                    Stepper(
                        loc.f("prayerPage.minutesShort", coordinator.preferences.prayer.urgentWindowEndingMinutes, fallback: "\(coordinator.preferences.prayer.urgentWindowEndingMinutes) min"),
                        value: coordinator.binding(\.prayer.urgentWindowEndingMinutes),
                        in: 5...45,
                        step: 5
                    )
                    .font(.system(size: 12.5, design: .monospaced))
                }
            }

            HStack {
                Text(loc.t("prayerPage.defer", fallback: "Yield before prayer"))
                    .font(SukunType.body)
                Spacer()
                Stepper(
                    coordinator.preferences.prayer.deferStretchMinutesBeforePrayer == 0
                        ? loc.t("calendars.valueOff", fallback: "Off")
                        : loc.f("prayerPage.minutesShort", coordinator.preferences.prayer.deferStretchMinutesBeforePrayer, fallback: "\(coordinator.preferences.prayer.deferStretchMinutesBeforePrayer) min"),
                    value: coordinator.binding(\.prayer.deferStretchMinutesBeforePrayer),
                    in: 0...15,
                    step: 1
                )
                .font(.system(size: 12.5, design: .monospaced))
            }

            Toggle(loc.t("prayerPage.chime", fallback: "Prayer chime"), isOn: coordinator.binding(\.prayer.playPrayerChime))
                .font(SukunType.body)

            HStack {
                Spacer()
                Button(loc.t("sound.previewPrayer", fallback: "Preview prayer HUD")) {
                    coordinator.previewPrayerAlert()
                }
                .font(SukunType.captionMedium)
                .buttonStyle(.bordered)
            }
        }
    }

    private var dhikrSection: some View {
        let allDhikr = DhikrLibrary.items
        let safeIndex = allDhikr.isEmpty ? 0 : ((previewDhikrIndex % allDhikr.count) + allDhikr.count) % allDhikr.count
        let previewDhikr = allDhikr[safeIndex]
        let langPref = coordinator.preferences.prayer.dhikrLanguage
        let appLang = loc.activeLanguageCode
        let activeLangInfo = AppLanguages.info(for: appLang)
        let isArabicUI = appLang == "ar"
        let showTranslit = DhikrPresentation.showsTransliteration(preference: langPref, appLanguageCode: appLang)
        let previewMeaning = DhikrPresentation.showsMeaning(preference: langPref, appLanguageCode: appLang)
            ? DhikrPresentation.meaning(for: previewDhikr, preference: langPref, appLanguageCode: appLang)
            : nil

        let arabicOnlyBinding = Binding<Bool>(
            get: { coordinator.preferences.prayer.dhikrLanguage == .arabicOnly },
            set: { enabled in
                coordinator.updatePreferences { prefs in
                    prefs.prayer.dhikrLanguage = enabled ? .arabicOnly : .followApp
                }
            }
        )

        return SukunCard {
            HStack(spacing: SukunSpace.sm) {
                SukunEyebrow(text: loc.t("prayerPage.dhikrTitle", fallback: "DHIKR IN THE OVERLAY"))
                Spacer()
                SukunBadge(
                    text: langPref == .arabicOnly || isArabicUI
                        ? loc.t("dhikrLanguage.arabicOnly", fallback: "Arabic only")
                        : activeLangInfo.pickerLabel,
                    symbol: "globe",
                    tint: .teal
                )
            }

            Toggle(
                loc.t("prayerPage.showDhikr", fallback: "Show Dhikr during stretches"),
                isOn: coordinator.binding(\.prayer.showDhikrInStretchOverlay)
            )
            .font(SukunType.body)

            if !isArabicUI {
                Toggle(
                    loc.t("dhikrLanguage.arabicOnly", fallback: "Arabic only"),
                    isOn: arabicOnlyBinding
                )
                .font(SukunType.body)
            }

            Picker(loc.t("prayerPage.rotation", fallback: "Rotation"), selection: coordinator.binding(\.prayer.dhikrRotationMode)) {
                ForEach(DhikrRotationMode.allCases, id: \.self) { mode in
                    Text(ContentText.dhikrRotation(mode)).tag(mode)
                }
            }
            .font(SukunType.body)

            VStack(alignment: .leading, spacing: 6) {
                Text(previewDhikr.arabic)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft)
                if showTranslit {
                    Text(previewDhikr.transliteration)
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.teal)
                }
                if let previewMeaning, !previewMeaning.isEmpty {
                    Text(previewMeaning)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: SukunSpace.sm) {
                    Text(previewDhikr.source)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    HStack(spacing: 6) {
                        Button {
                            previewDhikrIndex = (safeIndex - 1 + allDhikr.count) % allDhikr.count
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Previous Dhikr")

                        Text("\(safeIndex + 1) / \(allDhikr.count)")
                            .font(SukunType.captionMedium.monospacedDigit())
                            .foregroundStyle(.secondary)

                        Button {
                            previewDhikrIndex = (safeIndex + 1) % allDhikr.count
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Next Dhikr")
                    }
                }
                .padding(.top, 2)
            }
            .padding(SukunSpace.md)
            .background(RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous).fill(.quaternary.opacity(0.45)))
        }
    }

    // MARK: - Search & Filter Helpers (DRY via CitySearch)

    private var filteredVaktijaLocations: [VaktijaLocation] {
        let all = coordinator.prayer.vaktijaLocations.isEmpty
            ? VaktijaBAProvider.fallbackLocations
            : coordinator.prayer.vaktijaLocations
        let trimmed = vaktijaFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        var results = PrayerTimesService.searchVaktijaLocations(all, query: trimmed, limit: 120)
        let selectedID = coordinator.preferences.prayer.vaktijaLocationID
        if !results.contains(where: { $0.id == selectedID }),
           let selected = all.first(where: { $0.id == selectedID }) {
            results.insert(selected, at: 0)
        }
        return results.isEmpty ? all : results
    }

    private var vaktijaEUCountryOptions: [(code: String, name: String)] {
        var seen: [String: String] = [:]
        for city in coordinator.prayer.vaktijaEULocations where !city.countryCode.isEmpty {
            if seen[city.countryCode] == nil {
                seen[city.countryCode] = city.displayCountryName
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

    private var loc: LocalizationController { coordinator.localization }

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

        SukunCard {
            SukunEyebrow(text: loc.t("prayerPage.customTitle", fallback: "CUSTOM PER-PRAYER TIMES"))

            SukunSegmentedControl(
                options: PrayerName.obligatoryPrayers,
                selection: $selectedCustomPrayer,
                fullWidth: true,
                accessibilityLabel: loc.t("prayerPage.customPrayer", fallback: "Prayer")
            ) { prayer in
                loc.t("prayer.\(prayer.rawValue)", fallback: prayer.displayName)
            }

            Picker(loc.t("prayerPage.customRule", fallback: "Rule"), selection: Binding(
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
                    Text(ContentText.prayerRuleMode(mode)).tag(mode)
                }
            }
            .font(SukunType.body)

            switch currentRule.mode {
            case .standard:
                Text(loc.t("prayerPage.customStandardNote", fallback: "Uses official Takvim / astronomical start time automatically."))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

            case .seasonalFixed:
                seasonalClockRow(
                    title: loc.t("prayerPage.customSummer", fallback: "Summer (DST)"),
                    hour: Binding(get: { currentRule.summerHour }, set: { h in updateRule { $0.summerHour = h } }),
                    minute: Binding(get: { currentRule.summerMinute }, set: { m in updateRule { $0.summerMinute = m } })
                )
                seasonalClockRow(
                    title: loc.t("prayerPage.customWinter", fallback: "Winter (standard)"),
                    hour: Binding(get: { currentRule.winterHour }, set: { h in updateRule { $0.winterHour = h } }),
                    minute: Binding(get: { currentRule.winterMinute }, set: { m in updateRule { $0.winterMinute = m } })
                )

            case .beforeSunrise:
                HStack {
                    Text(ContentText.prayerRuleMode(.beforeSunrise))
                        .font(SukunType.body)
                    Spacer()
                    Stepper(
                        loc.f("prayerPage.minutesShort", currentRule.minutesBeforeSunrise, fallback: "\(currentRule.minutesBeforeSunrise) min"),
                        value: Binding(get: { currentRule.minutesBeforeSunrise }, set: { m in updateRule { $0.minutesBeforeSunrise = m } }),
                        in: 10...90,
                        step: 5
                    )
                    .font(.system(size: 12.5, design: .monospaced))
                }

            case .offsetMinutes:
                HStack {
                    Text(ContentText.prayerRuleMode(.offsetMinutes))
                        .font(SukunType.body)
                    Spacer()
                    Stepper(
                        currentRule.offsetMinutes >= 0 ? "+\(currentRule.offsetMinutes) min" : "\(currentRule.offsetMinutes) min",
                        value: Binding(get: { currentRule.offsetMinutes }, set: { m in updateRule { $0.offsetMinutes = m } }),
                        in: -60...60,
                        step: 1
                    )
                    .font(.system(size: 12.5, design: .monospaced))
                }
            }

            if currentRule.mode != .standard {
                Toggle(loc.t("prayerPage.customClamp", fallback: "Never earlier than the official start"), isOn: Binding(
                    get: { currentRule.clampToEarliestValid },
                    set: { c in updateRule { $0.clampToEarliestValid = c } }
                ))
                .font(SukunType.callout)
            }
        }
    }

    private func seasonalClockRow(title: String, hour: Binding<Int>, minute: Binding<Int>) -> some View {
        HStack {
            Text(title)
                .font(SukunType.callout)
            Spacer()
            Picker("Hour", selection: hour) {
                ForEach(0..<24, id: \.self) { h in
                    Text(String(format: "%02d", h)).tag(h)
                }
            }
            .labelsHidden()
            .frame(width: 60)
            Text(":")
            Picker("Minute", selection: minute) {
                ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { m in
                    Text(String(format: "%02d", m)).tag(m)
                }
            }
            .labelsHidden()
            .frame(width: 60)
        }
    }
}
