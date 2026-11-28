import AppKit
import CoreGraphics
import Foundation

@MainActor
public final class HIDActivityProbe {
    private var isScreenLocked: Bool
    private var isSystemAsleep: Bool = false

    public var isScreenLockedOrAsleep: Bool {
        isScreenLocked || isSystemAsleep
    }

    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

    public init() {
        self.isScreenLocked = Self.queryCurrentSessionLocked()

        let wsCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isSystemAsleep = true }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isSystemAsleep = true }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isScreenLocked = true }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemAsleep = false
                    self?.isScreenLocked = Self.queryCurrentSessionLocked()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemAsleep = false
                    self?.isScreenLocked = Self.queryCurrentSessionLocked()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isScreenLocked = false }
            }
        )

        let distCenter = DistributedNotificationCenter.default()
        distributedObservers.append(
            distCenter.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isScreenLocked = true }
            }
        )
        distributedObservers.append(
            distCenter.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isScreenLocked = false }
            }
        )
    }

    isolated deinit {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for token in workspaceObservers {
            wsCenter.removeObserver(token)
        }
        let distCenter = DistributedNotificationCenter.default()
        for token in distributedObservers {
            distCenter.removeObserver(token)
        }
    }

    public func secondsSinceLastInput() -> TimeInterval {
        let eventTypes: [CGEventType] = [
            .keyDown,
            .keyUp,
            .mouseMoved,
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown,
            .scrollWheel,
            .flagsChanged
        ]
        let times = eventTypes.map {
            max(0, CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0))
        }
        return times.min() ?? 0
    }

    private static func queryCurrentSessionLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }
        if let locked = dict["CGSSessionScreenIsLocked"] as? Bool {
            return locked
        }
        if let lockedNumber = dict["CGSSessionScreenIsLocked"] as? NSNumber {
            return lockedNumber.boolValue
        }
        return false
    }
}
