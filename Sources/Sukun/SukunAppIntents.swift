import AppIntents
import Foundation

@MainActor
enum IntentBridge {
    static var startStretchHandler: (() -> Void)?
    static var startEyeResetHandler: (() -> Void)?
    static var snoozeHandler: ((Int) -> Void)?
}

struct StartStretchIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Stretch Break"
    static let description = IntentDescription("Immediately opens a guided stretch break.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        IntentBridge.startStretchHandler?()
        return .result(dialog: "Starting your stretch break.")
    }
}

struct StartEyeResetIntent: AppIntent {
    static let title: LocalizedStringResource = "Start 20-20-20 Eye Reset"
    static let description = IntentDescription("Starts a quick 20-second visual eye relaxation cue.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        IntentBridge.startEyeResetHandler?()
        return .result(dialog: "Look 20 feet away for 20 seconds and blink slowly.")
    }
}

struct SnoozeStretchIntent: AppIntent {
    static let title: LocalizedStringResource = "Snooze Stretch Reminders"
    static let description = IntentDescription("Pauses stretch reminders for 15 minutes.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Minutes", default: 15)
    var minutes: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clamped = max(5, min(minutes, 120))
        IntentBridge.snoozeHandler?(clamped)
        return .result(dialog: "Snoozed stretch reminders for \(clamped) minutes.")
    }
}

struct SukunShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartStretchIntent(),
            phrases: [
                "Start stretch break in \(.applicationName)",
                "Stretch now with \(.applicationName)"
            ],
            shortTitle: "Start Stretch",
            systemImageName: "figure.cooldown"
        )
        AppShortcut(
            intent: StartEyeResetIntent(),
            phrases: [
                "Start eye reset in \(.applicationName)",
                "Rest my eyes with \(.applicationName)"
            ],
            shortTitle: "Eye Reset",
            systemImageName: "eye.fill"
        )
        AppShortcut(
            intent: SnoozeStretchIntent(),
            phrases: [
                "Snooze \(.applicationName)"
            ],
            shortTitle: "Snooze Reminders",
            systemImageName: "moon.zzz.fill"
        )
    }
}
