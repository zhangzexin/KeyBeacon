import Foundation

public struct WatchedDeviceRule: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let vendorID: Int
    public let productID: Int
    public let productName: String
    public var customAlias: String?
    public let kind: USBDeviceKind

    public init(
        id: String? = nil,
        vendorID: Int,
        productID: Int,
        productName: String,
        customAlias: String? = nil,
        kind: USBDeviceKind = .other
    ) {
        self.vendorID = vendorID
        self.productID = productID
        self.productName = productName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.customAlias = customAlias
        self.kind = kind
        if let id, !id.isEmpty {
            self.id = id
        } else if vendorID > 0 && productID > 0 {
            self.id = String(format: "%04x:%04x", vendorID, productID)
        } else {
            self.id = "name:\(self.productName.lowercased())"
        }
    }

    public init(from device: USBDeviceInfo, customAlias: String? = nil) {
        self.init(
            id: device.matchKey,
            vendorID: device.vendorID,
            productID: device.productID,
            productName: device.displayName,
            customAlias: customAlias,
            kind: device.kind
        )
    }

    public var displayName: String {
        if let alias = customAlias?.trimmingCharacters(in: .whitespacesAndNewlines), !alias.isEmpty {
            return alias
        }
        if !productName.isEmpty {
            return productName
        }
        if vendorID > 0 && productID > 0 {
            return String(format: "%04X:%04X", vendorID, productID)
        }
        return "USB Device"
    }

    public var hasValidIDs: Bool {
        vendorID > 0 && productID > 0
    }

    public var vidPidString: String {
        String(format: "%04X:%04X", vendorID, productID)
    }

    public func matches(_ device: USBDeviceInfo) -> Bool {
        if hasValidIDs && device.hasValidIDs {
            return vendorID == device.vendorID && productID == device.productID
        }
        let ruleName = productName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let deviceName = device.productName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !ruleName.isEmpty, !deviceName.isEmpty else { return false }
        return ruleName == deviceName
    }
}
