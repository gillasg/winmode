import Foundation

/// Decides whether an app should be terminated after its last window closed.
public struct AutoQuitRules: Equatable, Sendable {
    public static let finderBundleID = "com.apple.finder"

    /// Apps that must never be auto-quit regardless of user settings.
    public static let permanentExclusions: Set<String> = [
        finderBundleID,
        "com.apple.dock",
        "com.apple.systemuiserver",
        "com.apple.loginwindow"
    ]

    /// Sensible defaults the user can remove.
    public static let defaultExclusions: [String] = [
        "com.apple.Terminal",
        "com.apple.ActivityMonitor"
    ]

    public private(set) var userExclusions: [String]

    public init(userExclusions: [String] = AutoQuitRules.defaultExclusions) {
        self.userExclusions = []
        for id in userExclusions { add(id) }
    }

    public func isExcluded(_ bundleID: String?) -> Bool {
        guard let id = bundleID?.trimmingCharacters(in: .whitespaces), !id.isEmpty else {
            return true // unknown apps are never touched
        }
        if Self.permanentExclusions.contains(where: { $0.caseInsensitiveCompare(id) == .orderedSame }) {
            return true
        }
        return userExclusions.contains { $0.caseInsensitiveCompare(id) == .orderedSame }
    }

    public func shouldQuit(bundleID: String?, remainingWindows: Int, ownBundleID: String? = nil) -> Bool {
        guard remainingWindows <= 0 else { return false }
        if let own = ownBundleID, own == bundleID { return false }
        return !isExcluded(bundleID)
    }

    /// Adds an exclusion. Returns false for blanks, duplicates and permanent entries.
    @discardableResult
    public mutating func add(_ bundleID: String) -> Bool {
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !isExcludedPermanently(id),
              !userExclusions.contains(where: { $0.caseInsensitiveCompare(id) == .orderedSame })
        else { return false }
        userExclusions.append(id)
        return true
    }

    public mutating func remove(_ bundleID: String) {
        userExclusions.removeAll { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public func isExcludedPermanently(_ bundleID: String) -> Bool {
        Self.permanentExclusions.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }
}
