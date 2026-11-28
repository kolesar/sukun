import Foundation

public struct M365UserProfile: Codable, Equatable, Sendable {
    public let displayName: String
    public let mail: String?
    public let userPrincipalName: String?
}

public final class MicrosoftGraphService: Sendable {
    private let urlSession: URLSession

    public init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
    }

    public func fetchProfile(accessToken: String) async throws -> M365UserProfile {
        guard let url = URL(string: "https://graph.microsoft.com/v1.0/me?$select=displayName,mail,userPrincipalName") else {
            throw URLError(.badURL)
        }
        let data = try await AuthorizedHTTPClient.get(
            url: url,
            bearerToken: accessToken,
            session: urlSession,
            errorDomain: "MicrosoftGraphService"
        )
        return try JSONDecoder().decode(M365UserProfile.self, from: data)
    }

    public func fetchTeamsPresence(accessToken: String) async throws -> TeamsPresenceSnapshot {
        guard let url = URL(string: "https://graph.microsoft.com/v1.0/me/presence") else {
            throw URLError(.badURL)
        }
        let data = try await AuthorizedHTTPClient.get(
            url: url,
            bearerToken: accessToken,
            session: urlSession,
            errorDomain: "MicrosoftGraphService"
        )
        return try Self.decodePresence(from: data)
    }

    public func fetchCalendarView(accessToken: String, from start: Date, to end: Date) async throws -> [CalendarEventSummary] {
        let parser = SharedISO8601Parser.shared
        var components = URLComponents(string: "https://graph.microsoft.com/v1.0/me/calendarView")
        components?.queryItems = [
            URLQueryItem(name: "startDateTime", value: parser.formatInternetDateTime(start)),
            URLQueryItem(name: "endDateTime", value: parser.formatInternetDateTime(end)),
            URLQueryItem(name: "$select", value: "id,subject,start,end,isAllDay,showAs,isCancelled"),
            URLQueryItem(name: "$top", value: "30")
        ]

        guard let url = components?.url else {
            throw URLError(.badURL)
        }
        let data = try await AuthorizedHTTPClient.get(
            url: url,
            bearerToken: accessToken,
            extraHeaders: ["Prefer": "outlook.timezone=\"UTC\""],
            session: urlSession,
            errorDomain: "MicrosoftGraphService"
        )
        return try Self.decodeCalendarEvents(from: data)
    }

    public static func decodePresence(from data: Data, fetchedAt: Date = Date()) throws -> TeamsPresenceSnapshot {
        struct PresenceDTO: Decodable {
            let availability: String?
            let activity: String?
        }
        let dto = try JSONDecoder().decode(PresenceDTO.self, from: data)
        return TeamsPresenceSnapshot(
            availability: dto.availability ?? "AvailabilityUnknown",
            activity: dto.activity ?? "ActivityUnknown",
            fetchedAt: fetchedAt
        )
    }

    public static func decodeCalendarEvents(from data: Data) throws -> [CalendarEventSummary] {
        struct DateTimeZoneDTO: Decodable {
            let dateTime: String
            let timeZone: String?
        }
        struct EventDTO: Decodable {
            let id: String
            let subject: String?
            let start: DateTimeZoneDTO
            let end: DateTimeZoneDTO
            let isAllDay: Bool?
            let showAs: String?
            let isCancelled: Bool?
        }
        struct ResponseDTO: Decodable {
            let value: [EventDTO]
        }

        let decoded = try JSONDecoder().decode(ResponseDTO.self, from: data)
        let parser = SharedISO8601Parser.shared

        return decoded.value.compactMap { item in
            if item.isCancelled == true { return nil }
            let showAs = (item.showAs ?? "busy").lowercased()
            let isBusy = showAs != "free"
            guard isBusy else { return nil }
            guard let startDate = parser.parseFlexibleTimestamp(item.start.dateTime, assumeUTCWhenZoneOmitted: true),
                  let endDate = parser.parseFlexibleTimestamp(item.end.dateTime, assumeUTCWhenZoneOmitted: true) else {
                return nil
            }
            let title = item.subject ?? "Outlook Meeting"
            return CalendarEventSummary(
                id: "m365:\(item.id)",
                title: title,
                startDate: startDate,
                endDate: endDate,
                isAllDay: item.isAllDay ?? false,
                isBusy: true,
                source: .microsoftOutlook,
                classification: EventKitCalendarService.heuristicClassification(for: title)
            )
        }
    }
}
