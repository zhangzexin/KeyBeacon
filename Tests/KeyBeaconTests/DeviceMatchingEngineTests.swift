import Testing
@testable import KeyBeaconCore

@Suite("DeviceMatchingEngine")
struct DeviceMatchingEngineTests {
    @Test func classifyCommonDevices() {
        let keyboard = USBDeviceInfo(registryEntryID: 1, vendorID: 0x3434, productID: 0x0100, productName: "Keychron Q1")
        #expect(keyboard.kind == .keyboard)

        let cyber = USBDeviceInfo(registryEntryID: 2, vendorID: 0x0000, productID: 0x0000, productName: "CYBER01")
        #expect(cyber.kind == .keyboard)

        let receiver = USBDeviceInfo(registryEntryID: 3, vendorID: 0x046d, productID: 0xc548, productName: "USB Receiver")
        #expect(receiver.kind == .hidReceiver)

        let hub = USBDeviceInfo(registryEntryID: 4, vendorID: 0x2109, productID: 0x2817, productName: "USB2.1 Hub", deviceClass: 9)
        #expect(hub.kind == .hub)

        let phone = USBDeviceInfo(registryEntryID: 5, vendorID: 0x12d1, productID: 0x107e, productName: "CDY-AN00")
        #expect(phone.kind == .other)
    }

    @Test func autoWatchFiltersHubsOtherAndBuiltInApple() {
        let devices = [
            USBDeviceInfo(registryEntryID: 1, vendorID: 0x05ac, productID: 0x0340, productName: "Apple Internal Keyboard"),
            USBDeviceInfo(registryEntryID: 2, vendorID: 0x2109, productID: 0x2817, productName: "USB2.1 Hub", deviceClass: 9),
            USBDeviceInfo(registryEntryID: 3, vendorID: 0x12d1, productID: 0x107e, productName: "CDY-AN00"),
            USBDeviceInfo(registryEntryID: 4, vendorID: 0x046d, productID: 0xc548, productName: "USB Receiver"),
            USBDeviceInfo(registryEntryID: 5, vendorID: 0x3434, productID: 0x0220, productName: "Keychron K2")
        ]

        let matched = DeviceMatchingEngine.matchedDevices(in: devices, rules: [], autoWatchExternalInput: true)
        #expect(matched.map(\.productName) == ["Keychron K2", "USB Receiver"])
    }

    @Test func explicitWatchlistOverridesAutoWatch() {
        let receiver = USBDeviceInfo(registryEntryID: 1, vendorID: 0x046d, productID: 0xc548, productName: "USB Receiver")
        let keyboard = USBDeviceInfo(registryEntryID: 2, vendorID: 0x3434, productID: 0x0220, productName: "Keychron K2")
        let rule = WatchedDeviceRule(from: receiver, customAlias: "Logitech Bolt")

        let matched = DeviceMatchingEngine.matchedDevices(
            in: [receiver, keyboard],
            rules: [rule],
            autoWatchExternalInput: true
        )
        #expect(matched.count == 1)
        #expect(matched.first?.productName == "USB Receiver")
        #expect(DeviceMatchingEngine.primaryDisplayName(devices: matched, rules: [rule]) == "Logitech Bolt")
    }

    @Test func ruleFallbackNameMatchingWhenIDsMissing() {
        let device = USBDeviceInfo(registryEntryID: 10, vendorID: 0, productID: 0, productName: "CYBER01")
        let rule = WatchedDeviceRule(vendorID: 0, productID: 0, productName: "cyber01", kind: .keyboard)
        #expect(rule.matches(device))

        let other = USBDeviceInfo(registryEntryID: 11, vendorID: 0, productID: 0, productName: "iPad")
        #expect(!rule.matches(other))
    }

    @Test func autoDetectKVMPrefersNonHubDevicesAndDeduplicates() {
        let hub = USBDeviceInfo(registryEntryID: 1, vendorID: 0x2109, productID: 0x2817, productName: "USB2.0 Hub", deviceClass: 9)
        let kbd1 = USBDeviceInfo(registryEntryID: 2, vendorID: 0x3434, productID: 0x0100, productName: "Keychron Q1")
        let kbd2 = USBDeviceInfo(registryEntryID: 99, vendorID: 0x3434, productID: 0x0100, productName: "Keychron Q1")
        let rx = USBDeviceInfo(registryEntryID: 3, vendorID: 0x046d, productID: 0xc548, productName: "USB Receiver")

        let detected = DeviceMatchingEngine.detectChangedDevices(
            baseline: [hub, kbd1, rx],
            observedEvents: [hub, kbd1, kbd2, rx]
        )
        #expect(detected.map(\.productName) == ["Keychron Q1", "USB Receiver"])
    }

    @Test func captureCardWithGenericHIDIsNotReceiver() {
        let captureKind = USBDeviceInfo.classify(
            productName: "Live Gamer Ultra-Video",
            vendorName: "AVerMedia",
            deviceClass: 0,
            hasKeyboardInterface: false,
            hasMouseInterface: false,
            hasGenericHIDInterface: true,
            hasMediaOrDataInterface: true
        )
        #expect(captureKind == .other)

        let receiverKind = USBDeviceInfo.classify(
            productName: "USB Receiver",
            vendorName: "Logitech",
            deviceClass: 0,
            hasKeyboardInterface: false,
            hasMouseInterface: false,
            hasGenericHIDInterface: true,
            hasMediaOrDataInterface: false
        )
        #expect(receiverKind == .hidReceiver)
    }

    @Test func dynamicSwitchRulesIsolateSwitchedDeviceAndHandleDescriptorSettle() {
        let cyberSparse = USBDeviceInfo(registryEntryID: 1, vendorID: 0x0000, productID: 0x0000, productName: "CYBER01")
        let cyberFull = USBDeviceInfo(registryEntryID: 1, vendorID: 0x1234, productID: 0x5678, productName: "CYBER01")
        let receiver = USBDeviceInfo(registryEntryID: 2, vendorID: 0x046d, productID: 0xc548, productName: "USB Receiver")
        let dynamicRule = WatchedDeviceRule(from: cyberSparse)

        // After CYBER01 detaches while permanent receiver stays connected
        let afterDetach = DeviceMatchingEngine.matchedDevices(
            in: [receiver],
            rules: [],
            autoWatchExternalInput: true,
            dynamicSwitchRules: [dynamicRule]
        )
        #expect(afterDetach.isEmpty)

        // When CYBER01 reconnects with full VID/PID descriptors settled
        let afterAttach = DeviceMatchingEngine.matchedDevices(
            in: [receiver, cyberFull],
            rules: [],
            autoWatchExternalInput: true,
            dynamicSwitchRules: [dynamicRule]
        )
        #expect(afterAttach.map(\.productName) == ["CYBER01"])

        // Explicit watchlist overrides dynamicSwitchRules
        let rule = WatchedDeviceRule(from: receiver)
        let explicit = DeviceMatchingEngine.matchedDevices(
            in: [receiver, cyberFull],
            rules: [rule],
            autoWatchExternalInput: true,
            dynamicSwitchRules: [dynamicRule]
        )
        #expect(explicit.map(\.productName) == ["USB Receiver"])
    }
}
