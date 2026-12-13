import AppKit
import ApplicationServices
import FullQuitCore
import Foundation

final class WindowMonitor {
    private var observers: [pid_t: AXObserver] = [:]
    private var knownWindowCounts: [pid_t: Int] = [:]
    private var pendingQuitChecks: [pid_t: DispatchWorkItem] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    private var isRunning = false

    private let debounceInterval: TimeInterval = 0.2

    var isEnabled: Bool = true {
        didSet {
            if !isEnabled {
                cancelAllPendingChecks()
            }
        }
    }

    deinit {
        stop()
    }

    func start() {
        guard !isRunning else { return }
        guard AXIsProcessTrusted() else { return }
        isRunning = true

        let nc = NSWorkspace.shared.notificationCenter
        workspaceTokens.append(
            nc.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                    return
                }
                self?.attach(to: app)
            }
        )

        workspaceTokens.append(
            nc.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                    return
                }
                self?.detach(pid: app.processIdentifier)
            }
        )

        workspaceTokens.append(
            nc.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                    return
                }
                self?.attach(to: app)
                self?.refreshWindowCount(for: app.processIdentifier)
            }
        )

        for app in NSWorkspace.shared.runningApplications {
            attach(to: app)
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false

        let nc = NSWorkspace.shared.notificationCenter
        for token in workspaceTokens {
            nc.removeObserver(token)
        }
        workspaceTokens.removeAll()

        cancelAllPendingChecks()

        let pids = Array(observers.keys)
        for pid in pids {
            detach(pid: pid)
        }
        knownWindowCounts.removeAll()
    }

    private func attach(to app: NSRunningApplication) {
        let snapshot = makeSnapshot(app)
        guard QuitPolicy.shouldMonitor(snapshot) else { return }

        let pid = app.processIdentifier
        if observers[pid] != nil {
            return
        }

        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            guard let refcon else { return }
            let monitor = Unmanaged<WindowMonitor>.fromOpaque(refcon).takeUnretainedValue()
            var elementPID: pid_t = 0
            AXUIElementGetPid(element, &elementPID)
            let name = notification as String
            DispatchQueue.main.async {
                monitor.handleAXNotification(name: name, pid: elementPID)
            }
        }

        let createResult = AXObserverCreate(pid, callback, &observer)
        guard createResult == .success, let observer else {
            return
        }

        let appElement = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let notifications = [
            kAXUIElementDestroyedNotification,
            kAXWindowCreatedNotification,
            kAXFocusedWindowChangedNotification
        ]

        var registeredAny = false
        for notification in notifications {
            let err = AXObserverAddNotification(observer, appElement, notification as CFString, refcon)
            if err == .success || err == .notificationAlreadyRegistered {
                registeredAny = true
            }
        }

        guard registeredAny else {
            return
        }

        CFRunLoopAddSource(
            CFRunLoopGetMain(),
            AXObserverGetRunLoopSource(observer),
            .defaultMode
        )

        observers[pid] = observer
        refreshWindowCount(for: pid)
    }

    private func detach(pid: pid_t) {
        pendingQuitChecks.removeValue(forKey: pid)?.cancel()
        knownWindowCounts.removeValue(forKey: pid)

        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(
            CFRunLoopGetMain(),
            AXObserverGetRunLoopSource(observer),
            .defaultMode
        )
    }

    private func cancelAllPendingChecks() {
        for item in pendingQuitChecks.values {
            item.cancel()
        }
        pendingQuitChecks.removeAll()
    }

    private func handleAXNotification(name: String, pid: pid_t) {
        guard isRunning, pid != 0 else { return }

        if name == kAXWindowCreatedNotification {
            pendingQuitChecks.removeValue(forKey: pid)?.cancel()
            refreshWindowCount(for: pid)
            return
        }

        if name == kAXFocusedWindowChangedNotification {
            if let windows = fetchWindowSnapshots(for: pid) {
                let count = QuitPolicy.countableWindowCount(in: windows)
                if count > 0 {
                    pendingQuitChecks.removeValue(forKey: pid)?.cancel()
                    knownWindowCounts[pid] = count
                }
            }
            return
        }

        if name == kAXUIElementDestroyedNotification {
            guard isEnabled else { return }
            let previousCount = knownWindowCounts[pid] ?? 0
            guard previousCount > 0 else { return }
            scheduleQuitCheck(for: pid)
        }
    }

    private func scheduleQuitCheck(for pid: pid_t) {
        pendingQuitChecks.removeValue(forKey: pid)?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            self?.performQuitCheck(for: pid)
        }
        pendingQuitChecks[pid] = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceInterval, execute: workItem)
    }

    private func performQuitCheck(for pid: pid_t) {
        pendingQuitChecks.removeValue(forKey: pid)

        guard isRunning, isEnabled else { return }
        guard let app = NSRunningApplication(processIdentifier: pid) else {
            detach(pid: pid)
            return
        }

        let snapshot = makeSnapshot(app)
        let previouslyHadWindows = (knownWindowCounts[pid] ?? 0) > 0
        let currentWindows = fetchWindowSnapshots(for: pid)

        if QuitPolicy.shouldQuit(
            app: snapshot,
            previouslyHadWindows: previouslyHadWindows,
            currentWindows: currentWindows
        ) {
            knownWindowCounts[pid] = 0
            app.terminate()
        } else if let currentWindows {
            knownWindowCounts[pid] = QuitPolicy.countableWindowCount(in: currentWindows)
        }
    }

    private func refreshWindowCount(for pid: pid_t) {
        guard let windows = fetchWindowSnapshots(for: pid) else { return }
        knownWindowCounts[pid] = QuitPolicy.countableWindowCount(in: windows)
    }

    private func makeSnapshot(_ app: NSRunningApplication) -> AppSnapshot {
        AppSnapshot(
            bundleIdentifier: app.bundleIdentifier,
            processIdentifier: app.processIdentifier,
            isRegularApp: app.activationPolicy == .regular,
            isHidden: app.isHidden,
            isTerminated: app.isTerminated
        )
    }

    private func fetchWindowSnapshots(for pid: pid_t) -> [WindowSnapshot]? {
        let appElement = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)

        guard error == .success else {
            return nil
        }

        guard let axWindows = value as? [AXUIElement] else {
            return []
        }

        return axWindows.map { windowElement in
            let role = copyStringAttribute(windowElement, attribute: kAXRoleAttribute)
            let subrole = copyStringAttribute(windowElement, attribute: kAXSubroleAttribute)
            let size = copySizeAttribute(windowElement, attribute: kAXSizeAttribute) ?? .zero
            let isMinimized = copyBoolAttribute(windowElement, attribute: kAXMinimizedAttribute) ?? false

            return WindowSnapshot(
                role: role,
                subrole: subrole,
                width: Double(size.width),
                height: Double(size.height),
                isMinimized: isMinimized
            )
        }
    }

    private func copyStringAttribute(_ element: AXUIElement, attribute: String) -> String? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard error == .success else { return nil }
        return value as? String
    }

    private func copyBoolAttribute(_ element: AXUIElement, attribute: String) -> Bool? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard error == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }

    private func copySizeAttribute(_ element: AXUIElement, attribute: String) -> CGSize? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard error == .success, let value else { return nil }
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        var size = CGSize.zero
        guard AXValueGetValue(axValue, .cgSize, &size) else { return nil }
        return size
    }
}
