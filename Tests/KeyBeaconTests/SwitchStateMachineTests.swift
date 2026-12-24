import Foundation
import Testing
@testable import KeyBeaconCore

@Suite("SwitchStateMachine & Settings")
struct SwitchStateMachineTests {
    private let kbd = USBDeviceInfo(registryEntryID: 1, vendorID: 0x3434, productID: 0x0100, productName: "Keychron Q1")
    private let mouse = USBDeviceInfo(registryEntryID: 2, vendorID: 0x046d, productID: 0xc092, productName: "G Pro Wireless")

    @Test func initialSnapshotAndTransitions() {
        var sm = SwitchStateMachine()

        // First snapshot with keyboard connected must emit initialSnapshot (no transient HUD)
        let first = sm.applySnapshot([kbd])
        #expect(first == .initialSnapshot(isActive: true, devices: [kbd]))
        #expect(sm.isActive)

        // Repeating same state emits unchanged
        #expect(sm.applySnapshot([kbd]) == .unchanged)

        // Adding mouse while still active emits devicesUpdated
        #expect(sm.applySnapshot([kbd, mouse]) == .devicesUpdated(devices: [kbd, mouse]))

        // Removing all emits switchedOut
        #expect(sm.applySnapshot([]) == .switchedOut)
        #expect(!sm.isActive)

        // Repeating empty emits unchanged
        #expect(sm.applySnapshot([]) == .unchanged)

        // Reconnecting emits switchedIn
        #expect(sm.applySnapshot([kbd]) == .switchedIn(devices: [kbd]))
        #expect(sm.isActive)
    }

    @Test func settingsPresetSwitchingAndCodableRoundTrip() throws {
        var settings = AppSettings()
        #expect(settings.primaryStyle == .pill)
        #expect(settings.showPill)
        #expect(!settings.showBorder)
        #expect(!settings.showCenterHUD)

        settings.applyPreset(.border)
        #expect(settings.primaryStyle == .border)
        #expect(!settings.showPill)
        #expect(settings.showBorder)
        #expect(!settings.showCenterHUD)
        #expect(settings.highlightMenuBar)

        settings.applyPreset(.hud)
        #expect(settings.primaryStyle == .hud)
        #expect(!settings.showPill)
        #expect(!settings.showBorder)
        #expect(settings.showCenterHUD)
        #expect(settings.highlightMenuBar)

        settings.accentTheme = .aurora
        settings.watchedDevices = [WatchedDeviceRule(from: kbd, customAlias: "Desk KBD")]
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded == settings)
    }

    @Test func settingsStorePersistence() {
        let suiteName = "dev.keybeacon.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        var settings = store.load()
        settings.applyPreset(.border)
        settings.accentTheme = .violet
        settings.machineLabel = "Mac Mini"
        store.save(settings)

        let reloaded = store.load()
        #expect(reloaded.primaryStyle == .border)
        #expect(reloaded.accentTheme == .violet)
        #expect(reloaded.machineLabel == "Mac Mini")

        let reset = store.reset()
        #expect(reset.primaryStyle == .pill)
    }

    @Test func legacySettingsJSONWithoutSelectedDisplayIDsDecodesCleanly() throws {
        let legacyJSON = """
        {
          "primaryStyle": "border",
          "showPill": false,
          "showBorder": true,
          "showCenterHUD": false,
          "accentTheme": "aurora",
          "displayScope": "mainOnly",
          "machineLabel": "Desk Mac"
        }
        """
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        #expect(decoded.primaryStyle == .border)
        #expect(decoded.showBorder)
        #expect(decoded.accentTheme == .aurora)
        #expect(decoded.displayScope == .mainOnly)
        #expect(decoded.selectedDisplayIDs.isEmpty)
        #expect(decoded.machineLabel == "Desk Mac")
    }

    @Test func selectedScreensDisplayScopeRoundTrips() throws {
        var settings = AppSettings()
        settings.displayScope = .selectedScreens
        settings.selectedDisplayIDs = [1, 69734208]

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded.displayScope == .selectedScreens)
        #expect(decoded.selectedDisplayIDs == [1, 69734208])
    }
}
