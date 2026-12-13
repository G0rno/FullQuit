import FullQuitCore
import Foundation

@main
struct QuitPolicyTestRunner {
    private static var passed = 0
    private static var failed = 0

    private static func expect(_ condition: Bool, _ name: String, file: StaticString = #file, line: UInt = #line) {
        if condition {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL: \(name) (\(file):\(line))\n", stderr)
        }
    }

    private static func makeApp(
        bundleID: String? = "com.example.App",
        pid: Int32 = 100,
        isRegular: Bool = true,
        isHidden: Bool = false,
        isTerminated: Bool = false
    ) -> AppSnapshot {
        AppSnapshot(
            bundleIdentifier: bundleID,
            processIdentifier: pid,
            isRegularApp: isRegular,
            isHidden: isHidden,
            isTerminated: isTerminated
        )
    }

    private static func makeWindow(
        role: String? = "AXWindow",
        subrole: String? = "AXStandardWindow",
        width: Double = 800,
        height: Double = 600,
        isMinimized: Bool = false
    ) -> WindowSnapshot {
        WindowSnapshot(
            role: role,
            subrole: subrole,
            width: width,
            height: height,
            isMinimized: isMinimized
        )
    }

    static func main() {
        expect(!QuitPolicy.shouldMonitor(makeApp(bundleID: "com.apple.finder")), "Protects Finder")
        expect(!QuitPolicy.shouldMonitor(makeApp(bundleID: "com.g0rno.FullQuit")), "Protects FullQuit itself")
        expect(QuitPolicy.shouldMonitor(makeApp(bundleID: "com.apple.Safari")), "Monitors regular apps")
        expect(!QuitPolicy.shouldMonitor(makeApp(isRegular: false)), "Ignores non-regular apps")
        expect(!QuitPolicy.shouldMonitor(makeApp(isTerminated: true)), "Ignores terminated apps")

        let app = makeApp()
        expect(
            QuitPolicy.shouldQuit(app: app, previouslyHadWindows: true, currentWindows: []),
            "Quits when last window closes"
        )
        expect(
            !QuitPolicy.shouldQuit(app: app, previouslyHadWindows: true, currentWindows: [makeWindow()]),
            "Does not quit when a standard window remains"
        )

        let minimized = makeWindow(subrole: "AXUnknown", width: 0, height: 0, isMinimized: true)
        expect(
            !QuitPolicy.shouldQuit(app: app, previouslyHadWindows: true, currentWindows: [minimized]),
            "Does not quit when a minimized window remains"
        )

        let sheet = makeWindow(subrole: "AXSheet", width: 400, height: 200)
        expect(
            !QuitPolicy.shouldQuit(app: app, previouslyHadWindows: true, currentWindows: [sheet]),
            "Does not quit when a Save dialog or sheet is open"
        )

        let ghost = makeWindow(subrole: "AXUnknown", width: 0, height: 0, isMinimized: false)
        expect(
            QuitPolicy.shouldQuit(app: app, previouslyHadWindows: true, currentWindows: [ghost]),
            "Ignores ghost zero-size unknown windows"
        )

        expect(
            !QuitPolicy.shouldQuit(app: app, previouslyHadWindows: false, currentWindows: []),
            "Does not quit if app never had windows"
        )
        expect(
            !QuitPolicy.shouldQuit(app: makeApp(isHidden: true), previouslyHadWindows: true, currentWindows: []),
            "Does not quit when app is hidden"
        )
        expect(
            !QuitPolicy.shouldQuit(app: app, previouslyHadWindows: true, currentWindows: nil),
            "Does not quit when Accessibility query fails"
        )

        print("FullQuitCoreTests: \(passed) passed, \(failed) failed")
        if failed > 0 {
            exit(1)
        }
    }
}
