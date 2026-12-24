import Foundation
import Testing
@testable import KeyBeaconCore

@Suite("Localization")
struct LocalizationTests {
    private func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
        }
    }

    private func allStrings(for l10n: L10n) -> [String] {
        var values: [String] = [
            l10n.statusActive,
            l10n.statusStandby,
            l10n.statusPreview,
            l10n.statusBadgeActive,
            l10n.statusBadgeStandby,
            l10n.statusBadgePreview,
            l10n.autoTrackBadge,
            l10n.statusTooltipActive,
            l10n.statusTooltipStandby,
            l10n.hudTitleConnected,
            l10n.hudTitleDisconnected,
            l10n.autoDetectActiveHint,
            l10n.noDeviceWatched,
            l10n.previewDeviceName,
            l10n.popoverDevicesTitle,
            l10n.autoTrackedHint,
            l10n.pinButton,
            l10n.allAutoChip,
            l10n.styleSectionTitle,
            l10n.stylePill,
            l10n.styleBorder,
            l10n.styleHUD,
            l10n.styleCustom,
            l10n.stylePillDesc,
            l10n.styleBorderDesc,
            l10n.styleHUDDesc,
            l10n.layerPill,
            l10n.layerBorder,
            l10n.layerHUD,
            l10n.layerMenuBar,
            l10n.themeSectionTitle,
            l10n.previewButton,
            l10n.settingsButton,
            l10n.settingsShortButton,
            l10n.quitButton,
            l10n.soundOn,
            l10n.soundMuted,
            l10n.settingsWindowTitle,
            l10n.tabAppearance,
            l10n.tabDevices,
            l10n.tabBehavior,
            l10n.tabAbout,
            l10n.machineLabelTitle,
            l10n.machineLabelPlaceholder,
            l10n.displayScopeTitle,
            l10n.displayPrimary,
            l10n.displayMainOnly,
            l10n.displayAllScreens,
            l10n.displayActiveScreen,
            l10n.displaySelectedScreens,
            l10n.primaryDisplayBadge,
            l10n.popoverDisplayTitle,
            l10n.displayAllShort,
            l10n.displayPrimaryShort,
            l10n.displayActiveShort,
            l10n.displaySelectedShort,
            l10n.restoreAutoButton,
            l10n.customColorTitle,
            l10n.pillOptionsTitle,
            l10n.pillPositionTitle,
            l10n.persistentDisplay,
            l10n.autoHideSecondsTitle,
            l10n.pillShowDeviceNameTitle,
            l10n.pillCompactTitle,
            l10n.borderOptionsTitle,
            l10n.borderThicknessTitle,
            l10n.borderGlowIntensityTitle,
            l10n.borderAnimationTitle,
            l10n.hudOptionsTitle,
            l10n.hudDurationTitle,
            l10n.hudShowOnDisconnectTitle,
            l10n.previewNowButton,
            l10n.kvmWizardTitle,
            l10n.kvmWizardIdleDesc,
            String(format: l10n.kvmWizardListeningDesc, 10),
            l10n.kvmWizardStart,
            l10n.kvmWizardStop,
            l10n.kvmWizardApply,
            l10n.kvmWizardNothingYet,
            l10n.autoWatchTitle,
            l10n.autoWatchSubtitle,
            l10n.inputDevicesHeader,
            l10n.otherDevicesHeader,
            l10n.watchlistHeader,
            l10n.clearWatchlistButton,
            l10n.refreshDevicesButton,
            l10n.statusConnectedTag,
            l10n.statusOfflineTag,
            l10n.launchAtLoginTitle,
            l10n.soundOnConnectTitle,
            l10n.soundOnDisconnectTitle,
            l10n.soundNone,
            l10n.languageTitle,
            l10n.languageSystem,
            l10n.resetDefaultsButton,
            l10n.zeroPermTitle,
            l10n.zeroPermDesc,
            l10n.aboutSubtitle,
            l10n.versionPrefix,
            l10n.licenseLabel
        ]
        values += AccentTheme.allCases.map { l10n.themeName($0) }
        values += PillPosition.allCases.map { l10n.pillPositionName($0) }
        values += BorderAnimationStyle.allCases.map { l10n.borderAnimationName($0) }
        values += USBDeviceKind.allCases.map { l10n.deviceKindName($0) }
        return values
    }

    @Test func englishStringsAreNonEmptyAndContainNoCJK() {
        let en = L10n(language: .en)
        #expect(!en.isChinese)
        for text in allStrings(for: en) {
            #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!containsCJK(text), "Found unexpected CJK in English string: \(text)")
        }
    }

    @Test func chineseStringsAreNonEmptyAndLocalized() {
        let zh = L10n(language: .zhHans)
        #expect(zh.isChinese)
        for text in allStrings(for: zh) {
            #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        #expect(containsCJK(zh.statusActive))
        #expect(containsCJK(zh.popoverDisplayTitle))
    }

    @Test func languagePreferencePersistsInSettingsStore() {
        let suiteName = "dev.keybeacon.l10n.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        var settings = store.load()
        settings.language = .en
        store.save(settings)
        #expect(store.load().language == .en)

        settings.language = .zhHans
        store.save(settings)
        #expect(store.load().language == .zhHans)
    }
}
