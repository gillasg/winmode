import AppKit
import ScreenCaptureKit

/// Captures window thumbnails with ScreenCaptureKit. Returns nil (never throws or
/// crashes) when Screen Recording permission is missing, so callers fall back to
/// icon + title cards.
enum WindowThumbnailer {
    static var isAvailable: Bool { CGPreflightScreenCaptureAccess() }

    static func capture(windowIDs: [CGWindowID], maxSize: CGSize,
                        completion: @escaping ([CGWindowID: NSImage]) -> Void) {
        guard isAvailable, !windowIDs.isEmpty else { completion([:]); return }
        Task.detached(priority: .userInitiated) {
            var out: [CGWindowID: NSImage] = [:]
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(
                    true, onScreenWindowsOnly: false)
                for id in windowIDs {
                    guard let window = content.windows.first(where: { $0.windowID == id }) else { continue }
                    let filter = SCContentFilter(desktopIndependentWindow: window)
                    let config = SCStreamConfiguration()
                    let scale = min(maxSize.width / max(window.frame.width, 1),
                                    maxSize.height / max(window.frame.height, 1), 1) * 2
                    config.width = max(Int(window.frame.width * scale), 2)
                    config.height = max(Int(window.frame.height * scale), 2)
                    config.showsCursor = false
                    if let cg = try? await SCScreenshotManager.captureImage(contentFilter: filter,
                                                                           configuration: config) {
                        out[id] = NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
                    }
                }
            } catch {
                // Permission revoked mid-session or capture service busy: degrade silently.
            }
            let result = out
            await MainActor.run { completion(result) }
        }
    }
}
