import Foundation
import Intents

@MainActor
public final class FocusStatusProbe {
    public init() {}

    public var isUsageDescriptionConfigured: Bool {
        guard let desc = Bundle.main.object(forInfoDictionaryKey: "NSFocusStatusUsageDescription") as? String else {
            return false
        }
        return !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var authorizationStatus: INFocusStatusAuthorizationStatus {
        guard isUsageDescriptionConfigured else { return .restricted }
        return INFocusStatusCenter.default.authorizationStatus
    }

    public func isFocused() -> Bool {
        guard isUsageDescriptionConfigured else { return false }
        let center = INFocusStatusCenter.default
        guard center.authorizationStatus == .authorized else {
            return false
        }
        return center.focusStatus.isFocused ?? false
    }

    public func requestAuthorizationIfNeeded() async -> INFocusStatusAuthorizationStatus {
        guard isUsageDescriptionConfigured else { return .restricted }
        let center = INFocusStatusCenter.default
        if center.authorizationStatus != .notDetermined {
            return center.authorizationStatus
        }
        return await withCheckedContinuation { continuation in
            center.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}
