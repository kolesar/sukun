import AppKit
import CoreAudio
import CoreMediaIO
import Foundation

public struct HardwareMediaState: Equatable, Sendable {
    public let isMicrophoneActive: Bool
    public let isCameraActive: Bool
    public let isFullScreenPresentation: Bool
    public let isTeamsRunning: Bool

    public init(
        isMicrophoneActive: Bool,
        isCameraActive: Bool,
        isFullScreenPresentation: Bool,
        isTeamsRunning: Bool
    ) {
        self.isMicrophoneActive = isMicrophoneActive
        self.isCameraActive = isCameraActive
        self.isFullScreenPresentation = isFullScreenPresentation
        self.isTeamsRunning = isTeamsRunning
    }
}

@MainActor
public enum MediaActivityProbe {
    private static let teamsBundleIDs: Set<String> = [
        "com.microsoft.teams2",
        "com.microsoft.teams"
    ]

    private static let presentationBundleIDs: Set<String> = [
        "com.apple.iWork.Keynote",
        "com.microsoft.Powerpoint",
        "org.libreoffice.script"
    ]

    public static func currentState() -> HardwareMediaState {
        let mic = isAnyInputAudioDeviceRunning()
        let cam = isAnyCameraDeviceRunning()
        let presentation = isPresentationOrFullScreenAppActive()
        let teamsRunning = NSWorkspace.shared.runningApplications.contains { app in
            guard let id = app.bundleIdentifier else { return false }
            return teamsBundleIDs.contains(id)
        }

        return HardwareMediaState(
            isMicrophoneActive: mic,
            isCameraActive: cam,
            isFullScreenPresentation: presentation,
            isTeamsRunning: teamsRunning
        )
    }

    private static func isPresentationOrFullScreenAppActive() -> Bool {
        let options = NSApplication.shared.currentSystemPresentationOptions
        // True lockdown / kiosk presentation mode disables process switching.
        if options.contains(.disableProcessSwitching) {
            return true
        }
        // Only treat standard macOS full-screen Spaces as a presentation when a dedicated slide app is frontmost.
        if options.contains(.fullScreen),
           let frontBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           presentationBundleIDs.contains(frontBundleID) {
            return true
        }
        return false
    }

    private static func isAnyInputAudioDeviceRunning() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        )
        guard sizeStatus == noErr, dataSize > 0 else { return false }

        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = Array(repeating: AudioDeviceID(0), count: deviceCount)
        let dataStatus = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceIDs
        )
        guard dataStatus == noErr else { return false }

        for deviceID in deviceIDs {
            guard hasChannels(deviceID: deviceID, scope: kAudioObjectPropertyScopeInput) else { continue }
            if isInputRunning(deviceID: deviceID) {
                return true
            }
        }
        return false
    }

    private static func hasChannels(deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr, dataSize > 0 else {
            return false
        }

        let rawPointer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPointer.deallocate() }

        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, rawPointer) == noErr else {
            return false
        }

        let bufferList = rawPointer.assumingMemoryBound(to: AudioBufferList.self)
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        return buffers.contains { $0.mNumberChannels > 0 }
    }

    private static func isInputRunning(deviceID: AudioDeviceID) -> Bool {
        // Query input scope first so combo headsets (e.g. AirPods playing music) don't false-trigger mic active.
        var inputRunningAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var isRunning: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectGetPropertyData(deviceID, &inputRunningAddress, 0, nil, &dataSize, &isRunning) == noErr {
            return isRunning != 0
        }

        // For dedicated input-only microphones that don't respond on input scope, global running unambiguously means mic active.
        let isComboDevice = hasChannels(deviceID: deviceID, scope: kAudioObjectPropertyScopeOutput)
        guard !isComboDevice else { return false }

        var globalAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        isRunning = 0
        dataSize = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &globalAddress, 0, nil, &dataSize, &isRunning)
        return status == noErr && isRunning != 0
    }

    private static func isAnyCameraDeviceRunning() -> Bool {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )

        var dataSize: UInt32 = 0
        var dataUsed: UInt32 = 0
        let sizeStatus = CMIOObjectGetPropertyDataSize(
            CMIOObjectID(kCMIOObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        )
        guard sizeStatus == noErr, dataSize > 0 else { return false }

        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        var deviceIDs = Array(repeating: CMIODeviceID(0), count: count)
        let dataStatus = CMIOObjectGetPropertyData(
            CMIOObjectID(kCMIOObjectSystemObject),
            &address,
            0,
            nil,
            dataSize,
            &dataUsed,
            &deviceIDs
        )
        guard dataStatus == noErr else { return false }

        for deviceID in deviceIDs {
            var runningAddress = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            var isRunning: UInt32 = 0
            var used: UInt32 = 0
            let status = CMIOObjectGetPropertyData(
                deviceID,
                &runningAddress,
                0,
                nil,
                UInt32(MemoryLayout<UInt32>.size),
                &used,
                &isRunning
            )
            if status == noErr && isRunning != 0 {
                return true
            }
        }
        return false
    }
}
