import Foundation
import IOKit
import KeyBeaconCore

@MainActor
final class IOKitUSBMonitor {
    var onSnapshot: (([USBDeviceInfo]) -> Void)?
    var onDeviceAttached: ((USBDeviceInfo) -> Void)?
    var onDeviceDetached: ((USBDeviceInfo) -> Void)?

    nonisolated(unsafe) private var notificationPort: IONotificationPortRef?
    nonisolated(unsafe) private var matchedIterator: io_iterator_t = 0
    nonisolated(unsafe) private var terminatedIterator: io_iterator_t = 0
    private var activeDevicesByID: [UInt64: USBDeviceInfo] = [:]
    private var settleRefreshTask: Task<Void, Never>?
    private var reconcileTask: Task<Void, Never>?
    private var isStarted = false

    func start() {
        guard !isStarted else { return }
        isStarted = true

        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            return
        }
        self.notificationPort = port

        let runLoopSource = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        if let matchDict = IOServiceMatching("IOUSBHostDevice") {
            let kr = IOServiceAddMatchingNotification(
                port,
                kIOFirstMatchNotification,
                matchDict,
                Self.matchedCallback,
                selfPtr,
                &matchedIterator
            )
            if kr == KERN_SUCCESS {
                drainMatchedIterator(matchedIterator, isInitial: true)
            }
        }

        if let termDict = IOServiceMatching("IOUSBHostDevice") {
            let kr = IOServiceAddMatchingNotification(
                port,
                kIOTerminatedNotification,
                termDict,
                Self.terminatedCallback,
                selfPtr,
                &terminatedIterator
            )
            if kr == KERN_SUCCESS {
                drainTerminatedIterator(terminatedIterator, isInitial: true)
            }
        }

        emitSnapshot()
        startReconcileLoop()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        settleRefreshTask?.cancel()
        settleRefreshTask = nil
        reconcileTask?.cancel()
        reconcileTask = nil

        if matchedIterator != 0 {
            IOObjectRelease(matchedIterator)
            matchedIterator = 0
        }
        if terminatedIterator != 0 {
            IOObjectRelease(terminatedIterator)
            terminatedIterator = 0
        }
        if let port = notificationPort {
            let source = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            IONotificationPortDestroy(port)
            notificationPort = nil
        }
    }

    private func startReconcileLoop() {
        reconcileTask?.cancel()
        reconcileTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled, let self, self.isStarted else { return }
                let currentIDs = Self.currentRegistryEntryIDs()
                if currentIDs != Set(self.activeDevicesByID.keys) {
                    self.reconcileSnapshot()
                }
            }
        }
    }

    private func reconcileSnapshot() {
        let fresh = Self.scanAllDevices()
        let oldIDs = Set(activeDevicesByID.keys)
        let newIDs = Set(fresh.keys)

        let removedIDs = oldIDs.subtracting(newIDs)
        let addedIDs = newIDs.subtracting(oldIDs)

        let removedDevices = removedIDs.compactMap { activeDevicesByID[$0] }
        let addedDevices = addedIDs.compactMap { fresh[$0] }

        activeDevicesByID = fresh

        for device in removedDevices {
            onDeviceDetached?(device)
        }
        for device in addedDevices {
            onDeviceAttached?(device)
        }
        emitSnapshot()
    }

    func refreshSnapshot() {
        activeDevicesByID = Self.scanAllDevices()
        emitSnapshot()
    }

    private static func currentRegistryEntryIDs() -> Set<UInt64> {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iter) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iter) }

        var ids = Set<UInt64>()
        var service = IOIteratorNext(iter)
        while service != 0 {
            var entryID: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &entryID)
            ids.insert(entryID)
            IOObjectRelease(service)
            service = IOIteratorNext(iter)
        }
        return ids
    }

    private static func scanAllDevices() -> [UInt64: USBDeviceInfo] {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iter) == KERN_SUCCESS else {
            return [:]
        }
        defer { IOObjectRelease(iter) }

        var fresh: [UInt64: USBDeviceInfo] = [:]
        var service = IOIteratorNext(iter)
        while service != 0 {
            let info = Self.readDeviceInfo(from: service)
            fresh[info.registryEntryID] = info
            IOObjectRelease(service)
            service = IOIteratorNext(iter)
        }
        return fresh
    }

    deinit {
        if matchedIterator != 0 { IOObjectRelease(matchedIterator) }
        if terminatedIterator != 0 { IOObjectRelease(terminatedIterator) }
        if let port = notificationPort {
            IONotificationPortDestroy(port)
        }
    }

    private func drainMatchedIterator(_ iterator: io_iterator_t, isInitial: Bool) {
        var changed = false
        var service = IOIteratorNext(iterator)
        while service != 0 {
            let info = Self.readDeviceInfo(from: service)
            activeDevicesByID[info.registryEntryID] = info
            changed = true
            IOObjectRelease(service)
            if !isInitial {
                onDeviceAttached?(info)
            }
            service = IOIteratorNext(iterator)
        }
        if changed && !isInitial {
            emitSnapshot()
            settleRefreshTask?.cancel()
            settleRefreshTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self, self.isStarted else { return }
                self.refreshSnapshot()
            }
        }
    }

    private func drainTerminatedIterator(_ iterator: io_iterator_t, isInitial: Bool) {
        var changed = false
        var service = IOIteratorNext(iterator)
        while service != 0 {
            var entryID: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &entryID)
            let removed = activeDevicesByID.removeValue(forKey: entryID)
            let fallbackInfo = removed ?? Self.readDeviceInfo(from: service)
            changed = true
            IOObjectRelease(service)
            if !isInitial {
                onDeviceDetached?(fallbackInfo)
            }
            service = IOIteratorNext(iterator)
        }
        if changed && !isInitial {
            emitSnapshot()
            settleRefreshTask?.cancel()
            settleRefreshTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self, self.isStarted else { return }
                self.refreshSnapshot()
            }
        }
    }

    private func emitSnapshot() {
        let sorted = DeviceMatchingEngine.sortDevices(Array(activeDevicesByID.values))
        onSnapshot?(sorted)
    }

    private static let matchedCallback: IOServiceMatchingCallback = { refcon, iterator in
        guard let refcon else { return }
        let monitor = Unmanaged<IOKitUSBMonitor>.fromOpaque(refcon).takeUnretainedValue()
        MainActor.assumeIsolated {
            monitor.drainMatchedIterator(iterator, isInitial: false)
        }
    }

    private static let terminatedCallback: IOServiceMatchingCallback = { refcon, iterator in
        guard let refcon else { return }
        let monitor = Unmanaged<IOKitUSBMonitor>.fromOpaque(refcon).takeUnretainedValue()
        MainActor.assumeIsolated {
            monitor.drainTerminatedIterator(iterator, isInitial: false)
        }
    }

    private static func readDeviceInfo(from service: io_registry_entry_t) -> USBDeviceInfo {
        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(service, &entryID)

        var nameBuf = [CChar](repeating: 0, count: 256)
        IORegistryEntryGetName(service, &nameBuf)
        let nameLen = nameBuf.firstIndex(of: 0) ?? nameBuf.count
        let entryName = String(decoding: nameBuf[..<nameLen].map { UInt8(bitPattern: $0) }, as: UTF8.self)

        let props = readProperties(from: service)

        let productName = firstNonEmpty(
            props["USB Product Name"] as? String,
            props["kUSBProductString"] as? String,
            entryName
        )
        let vendorName = firstNonEmpty(
            props["USB Vendor Name"] as? String,
            props["kUSBVendorString"] as? String
        )
        let vendorID = readInt(props["idVendor"])
        let productID = readInt(props["idProduct"])
        let deviceClass = readInt(props["bDeviceClass"], default: -1)
        let locationID = UInt64(max(0, readInt(props["locationID"])))

        let interfaceFlags = inspectChildHIDInterfaces(service: service, depth: 0)

        let kind = USBDeviceInfo.classify(
            productName: productName,
            vendorName: vendorName,
            deviceClass: deviceClass,
            hasKeyboardInterface: interfaceFlags.hasKeyboard,
            hasMouseInterface: interfaceFlags.hasMouse,
            hasGenericHIDInterface: interfaceFlags.hasGenericHID,
            hasMediaOrDataInterface: interfaceFlags.hasMediaOrData
        )

        return USBDeviceInfo(
            registryEntryID: entryID,
            vendorID: vendorID,
            productID: productID,
            productName: productName,
            vendorName: vendorName,
            locationID: locationID,
            deviceClass: deviceClass,
            kind: kind
        )
    }

    private struct InterfaceFlags {
        var hasKeyboard = false
        var hasMouse = false
        var hasGenericHID = false
        var hasMediaOrData = false
    }

    private static let mediaOrDataInterfaceClasses: Set<Int> = [1, 2, 6, 8, 10, 14]

    private static func inspectChildHIDInterfaces(service: io_registry_entry_t, depth: Int) -> InterfaceFlags {
        guard depth < 2 else { return InterfaceFlags() }
        var flags = InterfaceFlags()

        var childIter: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(service, kIOServicePlane, &childIter) == KERN_SUCCESS else {
            return flags
        }
        defer { IOObjectRelease(childIter) }

        var child = IOIteratorNext(childIter)
        while child != 0 {
            if IOObjectConformsTo(child, "IOUSBHostInterface") != 0 {
                let props = readProperties(from: child)
                let interfaceClass = readInt(props["bInterfaceClass"], default: -1)
                let interfaceProtocol = readInt(props["bInterfaceProtocol"], default: -1)
                if interfaceClass == 3 {
                    flags.hasGenericHID = true
                    if interfaceProtocol == 1 {
                        flags.hasKeyboard = true
                    } else if interfaceProtocol == 2 {
                        flags.hasMouse = true
                    }
                } else if mediaOrDataInterfaceClasses.contains(interfaceClass) {
                    flags.hasMediaOrData = true
                }
            }
            if depth + 1 < 2 && IOObjectConformsTo(child, "IOUSBHostDevice") == 0 {
                let nested = inspectChildHIDInterfaces(service: child, depth: depth + 1)
                flags.hasKeyboard = flags.hasKeyboard || nested.hasKeyboard
                flags.hasMouse = flags.hasMouse || nested.hasMouse
                flags.hasGenericHID = flags.hasGenericHID || nested.hasGenericHID
                flags.hasMediaOrData = flags.hasMediaOrData || nested.hasMediaOrData
            }
            IOObjectRelease(child)
            child = IOIteratorNext(childIter)
        }
        return flags
    }

    private static func readProperties(from entry: io_registry_entry_t) -> [String: Any] {
        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private static func readInt(_ value: Any?, default fallback: Int = 0) -> Int {
        if let n = value as? Int { return n }
        if let n = value as? NSNumber { return n.intValue }
        if let n = value as? UInt64 { return Int(truncatingIfNeeded: n) }
        return fallback
    }

    private static func firstNonEmpty(_ candidates: String?...) -> String {
        for candidate in candidates {
            if let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }
}
