import Foundation
import Testing
@testable import WinModeCore

@Suite struct FeatureFlagTests {
    private func makeStore() -> FeatureFlagStore {
        let name = "winmode.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return FeatureFlagStore(defaults: d)
    }

    @Test func defaultsEnableEverythingExceptGestures() {
        let store = makeStore()
        for flag in FeatureFlag.allCases {
            #expect(store.isEnabled(flag) == (flag != .gestures), "\(flag)")
        }
    }

    @Test func valuesPersistAcrossStoreInstances() {
        let store = makeStore()
        store.set(.dockClick, false)
        store.set(.gestures, true)
        let reopened = FeatureFlagStore(defaults: store.defaults)
        #expect(reopened.isEnabled(.dockClick) == false)
        #expect(reopened.isEnabled(.gestures) == true)
    }

    @Test func keysMatchLegacyPreferenceNames() {
        let store = makeStore()
        store.defaults.set(false, forKey: "aeroSnap")
        #expect(store.isEnabled(.aeroSnap) == false)
    }

    @Test func resetRestoresDefaults() {
        let store = makeStore()
        FeatureFlag.allCases.forEach { store.set($0, !$0.defaultValue) }
        store.resetAll()
        #expect(store.snapshot() == Dictionary(uniqueKeysWithValues: FeatureFlag.allCases.map { ($0, $0.defaultValue) }))
    }

    @Test func childFlagsFollowParent() {
        let store = makeStore()
        #expect(store.isActive(.dockPreviewThumbnails))
        store.set(.dockPreview, false)
        #expect(!store.isActive(.dockPreviewThumbnails))
        #expect(!store.isActive(.dockPreviewQuickActions))
        #expect(store.isEnabled(.dockPreviewThumbnails)) // own value untouched
        store.set(.dockPreview, true)
        store.set(.dockPreviewQuickActions, false)
        #expect(!store.isActive(.dockPreviewQuickActions))
        #expect(store.isActive(.dockPreviewThumbnails))
    }

    @Test func modulesRequireAccessibility() {
        for kind in FeatureModuleKind.allCases {
            #expect(!kind.shouldRun(flags: { _ in true }, accessibilityGranted: false))
        }
    }

    @Test func togglingFlagGatesModuleLive() {
        let store = makeStore()
        #expect(FeatureModuleKind.dockClick.shouldRun(flags: store.isEnabled, accessibilityGranted: true))
        store.set(.dockClick, false)
        #expect(!FeatureModuleKind.dockClick.shouldRun(flags: store.isEnabled, accessibilityGranted: true))
        store.set(.dockClick, true)
        #expect(FeatureModuleKind.dockClick.shouldRun(flags: store.isEnabled, accessibilityGranted: true))
    }

    @Test func snapModuleRunsWhileEitherSnapModeIsOn() {
        let store = makeStore()
        store.set(.aeroSnap, false)
        #expect(FeatureModuleKind.snap.shouldRun(flags: store.isEnabled, accessibilityGranted: true))
        store.set(.keyboardSnap, false)
        #expect(!FeatureModuleKind.snap.shouldRun(flags: store.isEnabled, accessibilityGranted: true))
        store.set(.aeroSnap, true)
        #expect(FeatureModuleKind.snap.shouldRun(flags: store.isEnabled, accessibilityGranted: true))
    }
}
