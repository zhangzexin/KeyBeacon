import Foundation

public enum SwitchTransition: Equatable, Sendable {
    case initialSnapshot(isActive: Bool, devices: [USBDeviceInfo])
    case switchedIn(devices: [USBDeviceInfo])
    case switchedOut
    case devicesUpdated(devices: [USBDeviceInfo])
    case unchanged
}

public struct SwitchStateMachine: Sendable {
    public static let defaultConnectDebounceMs: Int = 60
    public static let defaultDisconnectDebounceMs: Int = 220

    public private(set) var hasInitialized: Bool = false
    public private(set) var isActive: Bool = false
    public private(set) var activeDevices: [USBDeviceInfo] = []

    public let connectDebounceMs: Int
    public let disconnectDebounceMs: Int

    public init(
        connectDebounceMs: Int = SwitchStateMachine.defaultConnectDebounceMs,
        disconnectDebounceMs: Int = SwitchStateMachine.defaultDisconnectDebounceMs
    ) {
        self.connectDebounceMs = connectDebounceMs
        self.disconnectDebounceMs = disconnectDebounceMs
    }

    public mutating func applySnapshot(_ matchedDevices: [USBDeviceInfo]) -> SwitchTransition {
        let nowActive = !matchedDevices.isEmpty

        if !hasInitialized {
            hasInitialized = true
            isActive = nowActive
            activeDevices = matchedDevices
            return .initialSnapshot(isActive: nowActive, devices: matchedDevices)
        }

        if nowActive && !isActive {
            isActive = true
            activeDevices = matchedDevices
            return .switchedIn(devices: matchedDevices)
        }

        if !nowActive && isActive {
            isActive = false
            activeDevices = []
            return .switchedOut
        }

        if nowActive && activeDevices.map(\.matchKey) != matchedDevices.map(\.matchKey) {
            activeDevices = matchedDevices
            return .devicesUpdated(devices: matchedDevices)
        }

        activeDevices = matchedDevices
        return .unchanged
    }

    public mutating func reset() {
        hasInitialized = false
        isActive = false
        activeDevices = []
    }
}
