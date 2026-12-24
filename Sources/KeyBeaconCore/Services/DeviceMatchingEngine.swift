import Foundation

public enum DeviceMatchingEngine {
    public static func matchedDevices(
        in connected: [USBDeviceInfo],
        rules: [WatchedDeviceRule],
        autoWatchExternalInput: Bool,
        dynamicSwitchRules: [WatchedDeviceRule] = []
    ) -> [USBDeviceInfo] {
        let filtered: [USBDeviceInfo]
        if !rules.isEmpty {
            filtered = connected.filter { device in
                rules.contains { $0.matches(device) }
            }
        } else if autoWatchExternalInput && !dynamicSwitchRules.isEmpty {
            filtered = connected.filter { device in
                dynamicSwitchRules.contains { $0.matches(device) }
            }
        } else if autoWatchExternalInput {
            filtered = connected.filter { device in
                !device.isLikelyBuiltInApple && device.kind.isInputPeripheral
            }
        } else {
            filtered = []
        }

        return sortDevices(filtered)
    }

    public static func detectChangedDevices(
        baseline: [USBDeviceInfo],
        observedEvents: [USBDeviceInfo]
    ) -> [USBDeviceInfo] {
        var seenKeys = Set<String>()
        var deduplicated: [USBDeviceInfo] = []

        for event in observedEvents {
            let key = event.matchKey
            if !seenKeys.contains(key) {
                seenKeys.insert(key)
                deduplicated.append(event)
            }
        }

        let nonHubs = deduplicated.filter { $0.kind != .hub }
        if !nonHubs.isEmpty {
            return sortDevices(nonHubs)
        }

        // Also compare baseline vs events fallback (already covered by observedEvents)
        return sortDevices(deduplicated)
    }

    public static func sortDevices(_ devices: [USBDeviceInfo]) -> [USBDeviceInfo] {
        devices.sorted { lhs, rhs in
            if lhs.kind.sortPriority != rhs.kind.sortPriority {
                return lhs.kind.sortPriority < rhs.kind.sortPriority
            }
            let cmp = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
            if cmp != .orderedSame {
                return cmp == .orderedAscending
            }
            return lhs.registryEntryID < rhs.registryEntryID
        }
    }

    public static func primaryDisplayName(
        devices: [USBDeviceInfo],
        rules: [WatchedDeviceRule]
    ) -> String? {
        guard let first = devices.first else { return nil }
        if let rule = rules.first(where: { $0.matches(first) }) {
            return rule.displayName
        }
        return first.displayName
    }
}
