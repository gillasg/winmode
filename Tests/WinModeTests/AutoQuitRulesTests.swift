import Testing
@testable import WinModeCore

@Suite struct AutoQuitRulesTests {
    @Test func quitsOnlyWhenNoWindowsRemain() {
        let rules = AutoQuitRules(userExclusions: [])
        #expect(rules.shouldQuit(bundleID: "com.google.Chrome", remainingWindows: 0))
        #expect(!rules.shouldQuit(bundleID: "com.google.Chrome", remainingWindows: 1))
    }

    @Test func finderIsAlwaysExcluded() {
        var rules = AutoQuitRules(userExclusions: [])
        rules.remove("com.apple.finder")
        let addedFinder = rules.add("com.apple.finder")
        #expect(!addedFinder)
        #expect(!rules.shouldQuit(bundleID: "com.apple.finder", remainingWindows: 0))
        #expect(!rules.shouldQuit(bundleID: "COM.APPLE.FINDER", remainingWindows: 0))
        #expect(!rules.userExclusions.contains("com.apple.finder"))
    }

    @Test func userExclusionsAreRespectedCaseInsensitively() {
        var rules = AutoQuitRules(userExclusions: [])
        let first = rules.add("com.spotify.client")
        let dup = rules.add("COM.SPOTIFY.CLIENT")
        #expect(first)
        #expect(!dup)
        #expect(!rules.shouldQuit(bundleID: "com.Spotify.client", remainingWindows: 0))
        rules.remove("com.spotify.client")
        #expect(rules.shouldQuit(bundleID: "com.spotify.client", remainingWindows: 0))
    }

    @Test func blankAndUnknownBundlesAreNeverQuit() {
        var rules = AutoQuitRules(userExclusions: [])
        let blank = rules.add("   ")
        #expect(!blank)
        #expect(!rules.shouldQuit(bundleID: nil, remainingWindows: 0))
        #expect(!rules.shouldQuit(bundleID: "", remainingWindows: 0))
    }

    @Test func neverQuitsItself() {
        let rules = AutoQuitRules(userExclusions: [])
        #expect(!rules.shouldQuit(bundleID: "dev.winmode.WinMode", remainingWindows: 0,
                                  ownBundleID: "dev.winmode.WinMode"))
    }

    @Test func defaultsAreDeduplicatedAndEditable() {
        var rules = AutoQuitRules(userExclusions: ["a.b", "a.b", " ", "com.apple.finder"])
        #expect(rules.userExclusions == ["a.b"])
        rules.remove("a.b")
        #expect(rules.userExclusions.isEmpty)
        #expect(AutoQuitRules().userExclusions == AutoQuitRules.defaultExclusions)
    }
}
