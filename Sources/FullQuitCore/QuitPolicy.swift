import Foundation

public struct AppSnapshot: Equatable, Sendable {
    public let bundleIdentifier: String?
    public let processIdentifier: Int32
    public let isRegularApp: Bool
    public let isHidden: Bool
    public let isTerminated: Bool

    public init(
        bundleIdentifier: String?,
        processIdentifier: Int32,
        isRegularApp: Bool,
        isHidden: Bool,
        isTerminated: Bool
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.processIdentifier = processIdentifier
        self.isRegularApp = isRegularApp
        self.isHidden = isHidden
        self.isTerminated = isTerminated
    }
}

public struct WindowSnapshot: Equatable, Sendable {
    public let role: String?
    public let subrole: String?
    public let width: Double
    public let height: Double
    public let isMinimized: Bool

    public init(
        role: String?,
        subrole: String?,
        width: Double,
        height: Double,
        isMinimized: Bool
    ) {
        self.role = role
        self.subrole = subrole
        self.width = width
        self.height = height
        self.isMinimized = isMinimized
    }
}

public enum QuitPolicy {
    /// System and self apps that must never be terminated automatically.
    public static let protectedBundleIdentifiers: Set<String> = [
        "com.apple.finder",
        "com.g0rno.FullQuit"
    ]

    /// Subroles that always represent real user-facing windows or dialogs.
    private static let countableSubroles: Set<String> = [
        "AXStandardWindow",
        "AXDialog",
        "AXSystemDialog",
        "AXSheet",
        "AXFloatingWindow"
    ]

    public static func shouldMonitor(_ app: AppSnapshot) -> Bool {
        guard app.isRegularApp, !app.isTerminated else {
            return false
        }
        if let bundleID = app.bundleIdentifier, protectedBundleIdentifiers.contains(bundleID) {
            return false
        }
        return true
    }

    public static func isCountableWindow(_ window: WindowSnapshot) -> Bool {
        guard window.role == "AXWindow" else {
            return false
        }
        if let subrole = window.subrole, countableSubroles.contains(subrole) {
            return true
        }
        if window.isMinimized {
            return true
        }
        return window.width > 1.0 && window.height > 1.0
    }

    public static func countableWindowCount(in windows: [WindowSnapshot]) -> Int {
        windows.reduce(0) { count, window in
            count + (isCountableWindow(window) ? 1 : 0)
        }
    }

    /// Returns true only when we have high confidence that the app's last window closed.
    public static func shouldQuit(
        app: AppSnapshot,
        previouslyHadWindows: Bool,
        currentWindows: [WindowSnapshot]?
    ) -> Bool {
        guard shouldMonitor(app) else {
            return false
        }
        guard !app.isHidden else {
            return false
        }
        guard previouslyHadWindows else {
            return false
        }
        guard let currentWindows else {
            // Accessibility query failed; never quit on an error.
            return false
        }
        return countableWindowCount(in: currentWindows) == 0
    }
}
