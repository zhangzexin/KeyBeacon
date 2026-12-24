import Foundation

public enum USBDeviceKind: String, Codable, CaseIterable, Sendable, Hashable {
    case keyboard
    case mouse
    case hidReceiver
    case hub
    case other

    public var sfSymbolName: String {
        switch self {
        case .keyboard: return "keyboard.fill"
        case .mouse: return "computermouse.fill"
        case .hidReceiver: return "dot.radiowaves.left.and.right"
        case .hub: return "cable.connector"
        case .other: return "cpu"
        }
    }

    public var sortPriority: Int {
        switch self {
        case .keyboard: return 0
        case .mouse: return 1
        case .hidReceiver: return 2
        case .other: return 3
        case .hub: return 4
        }
    }

    public var isInputPeripheral: Bool {
        switch self {
        case .keyboard, .mouse, .hidReceiver: return true
        case .hub, .other: return false
        }
    }
}

public struct USBDeviceInfo: Sendable, Equatable, Identifiable, Hashable {
    public let registryEntryID: UInt64
    public let vendorID: Int
    public let productID: Int
    public let productName: String
    public let vendorName: String
    public let locationID: UInt64
    public let deviceClass: Int
    public let kind: USBDeviceKind

    public var id: UInt64 { registryEntryID }

    public init(
        registryEntryID: UInt64,
        vendorID: Int,
        productID: Int,
        productName: String,
        vendorName: String = "",
        locationID: UInt64 = 0,
        deviceClass: Int = -1,
        kind: USBDeviceKind? = nil
    ) {
        self.registryEntryID = registryEntryID
        self.vendorID = vendorID
        self.productID = productID
        self.productName = productName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.vendorName = vendorName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.locationID = locationID
        self.deviceClass = deviceClass
        self.kind = kind ?? Self.classify(
            productName: self.productName,
            vendorName: self.vendorName,
            deviceClass: deviceClass,
            hasKeyboardInterface: false,
            hasMouseInterface: false,
            hasGenericHIDInterface: false
        )
    }

    public var displayName: String {
        if !productName.isEmpty { return productName }
        if !vendorName.isEmpty { return "\(vendorName) USB" }
        if hasValidIDs { return "USB \(vidPidString)" }
        return "USB Device"
    }

    public var hasValidIDs: Bool {
        vendorID > 0 && productID > 0
    }

    public var vidPidString: String {
        String(format: "%04X:%04X", vendorID, productID)
    }

    public var matchKey: String {
        if hasValidIDs {
            return String(format: "%04x:%04x", vendorID, productID)
        }
        return "name:\(productName.lowercased())"
    }

    public var isLikelyBuiltInApple: Bool {
        guard vendorID == 0x05ac else { return false }
        let lower = productName.lowercased()
        let builtInMarkers = ["internal", "built-in", "apple internal", "touch bar", "t2", "bridge"]
        return builtInMarkers.contains { lower.contains($0) }
    }

    public static func classify(
        productName: String,
        vendorName: String,
        deviceClass: Int,
        hasKeyboardInterface: Bool,
        hasMouseInterface: Bool,
        hasGenericHIDInterface: Bool,
        hasMediaOrDataInterface: Bool = false
    ) -> USBDeviceKind {
        let combined = "\(vendorName) \(productName)".lowercased()

        let keyboardKeywords = [
            "keyboard", "keychron", "hhkb", "cyber", "nuphy", "filco",
            "leopold", "realforce", "kbd", "qmk", "via", "varmilo", "ducky", "lofree", "iqunix"
        ]
        let mouseKeywords = [
            "mouse", "trackball", "trackpad", "g pro", "viper", "deathadder",
            "mx master", "mx anywhere", "basilisk", "superlight"
        ]
        let receiverKeywords = [
            "receiver", "unifying", "bolt", "dongle", "lightspeed", "2.4g", "wireless"
        ]
        let mediaOrDataKeywords = [
            "video", "audio", "camera", "webcam", "capture", "gamer", "lan",
            "ethernet", "adapter", "iphone", "ipad", "android", "disk", "ssd", "storage"
        ]

        let isKeyboardByName = keyboardKeywords.contains { combined.contains($0) }
        let isMouseByName = mouseKeywords.contains { combined.contains($0) }
        let isReceiverByName = receiverKeywords.contains { combined.contains($0) }
        let isMediaByName = mediaOrDataKeywords.contains { combined.contains($0) }

        if (deviceClass == 9 || combined.contains("hub")) && !isKeyboardByName && !isMouseByName && !hasKeyboardInterface && !hasMouseInterface {
            return .hub
        }
        if hasKeyboardInterface || isKeyboardByName {
            return .keyboard
        }
        if hasMouseInterface || isMouseByName {
            return .mouse
        }
        if isReceiverByName || (hasGenericHIDInterface && !hasMediaOrDataInterface && !isMediaByName) {
            return .hidReceiver
        }
        return .other
    }
}
