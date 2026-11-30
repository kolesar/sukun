@preconcurrency import EventKit
import Foundation

@MainActor
public final class EventKitCalendarService {
    private let store = EKEventStore()
    private var hadReadAccess = false

    public init() {}

    private func ensureStoreSyncedForReadAccess() -> Bool {
        guard hasReadAccess else {
            hadReadAccess = false
            return false
        }
        if !hadReadAccess {
            store.reset()
            hadReadAccess = true
        }
        return true
    }

    public var isUsageDescriptionConfigured: Bool {
        let full = (Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let legacy = (Bundle.main.object(forInfoDictionaryKey: "NSCalendarsUsageDescription") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (full?.isEmpty == false) || (legacy?.isEmpty == false)
    }

    public var authorizationStatus: EKAuthorizationStatus {
        guard isUsageDescriptionConfigured else { return .restricted }
        return EKEventStore.authorizationStatus(for: .event)
    }

    public var hasReadAccess: Bool {
        authorizationStatus == .fullAccess
    }

    public func requestFullAccess() async -> Bool {
        guard isUsageDescriptionConfigured else { return false }
        if hasReadAccess {
            _ = ensureStoreSyncedForReadAccess()
            return true
        }
        do {
            let granted = try await store.requestFullAccessToEvents()
            if granted {
                store.reset()
                hadReadAccess = true
            }
            return granted
        } catch {
            return false
        }
    }

    public func syncedAccountLabels() -> [String] {
        guard ensureStoreSyncedForReadAccess() else { return [] }
        var labels: [String] = []
        for source in store.sources {
            let title = source.title.trimmingCharacters(in: .whitespacesAndNewlines)
            switch source.sourceType {
            case .exchange:
                labels.append(title.isEmpty ? "Exchange / Outlook" : "Exchange (\(title))")
            case .calDAV:
                if title.localizedCaseInsensitiveContains("google") || title.localizedCaseInsensitiveContains("@gmail") {
                    labels.append("Google (\(title))")
                } else if title.localizedCaseInsensitiveContains("icloud") {
                    labels.append("iCloud")
                } else if !title.isEmpty {
                    labels.append(title)
                }
            default:
                break
            }
        }
        return Array(NSOrderedSet(array: labels)) as? [String] ?? labels
    }

    public func fetchEvents(from start: Date, to end: Date) -> [CalendarEventSummary] {
        guard ensureStoreSyncedForReadAccess() else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ekEvents = store.events(matching: predicate)

        return ekEvents.compactMap { event in
            guard !event.isAllDay else { return nil }
            let isBusy = event.availability == .busy || event.availability == .unavailable
            guard isBusy else { return nil }

            let sourceType = event.calendar.source?.sourceType
            let sourceTitle = event.calendar.source?.title ?? ""
            let source: CalendarSource
            if sourceType == .exchange {
                source = .microsoftOutlook
            } else if sourceType == .calDAV,
                      (sourceTitle.localizedCaseInsensitiveContains("google")
                        || sourceTitle.localizedCaseInsensitiveContains("@gmail")) {
                source = .googleCalendar
            } else {
                source = .appleEventKit
            }
            let id = event.eventIdentifier ?? UUID().uuidString

            return CalendarEventSummary(
                id: "ek:\(id):\(Int(event.startDate.timeIntervalSince1970))",
                title: event.title ?? "Calendar Event",
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                isBusy: true,
                source: source,
                classification: Self.heuristicClassification(for: event.title ?? "")
            )
        }
    }

    nonisolated public static func heuristicClassification(for title: String) -> EventClassification {
        let normalized = normalizeTokens(title)
        guard !normalized.isEmpty else { return .meeting }

        let personalKeywords = [
            "lunch", "ooo", "out of office", "pto", "vacation",
            "commute", "dentist", "doctor", "break", "walk"
        ]
        if personalKeywords.contains(where: { containsWholePhrase($0, in: normalized) }) {
            return .personalOrAway
        }

        let focusKeywords = [
            "focus", "deep work", "no meetings", "heads down", "coding block"
        ]
        if focusKeywords.contains(where: { containsWholePhrase($0, in: normalized) }) {
            return .focusBlock
        }

        return .meeting
    }

    nonisolated private static func normalizeTokens(_ raw: String) -> String {
        let words = raw
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        return words.joined(separator: " ")
    }

    nonisolated private static func containsWholePhrase(_ phrase: String, in normalizedText: String) -> Bool {
        let paddedText = " \(normalizedText) "
        let paddedPhrase = " \(phrase) "
        return paddedText.contains(paddedPhrase)
    }
}
