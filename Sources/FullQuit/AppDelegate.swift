import AppKit
import ApplicationServices
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let enabledKey = "FullQuit.Enabled"

    private var statusItem: NSStatusItem!
    private let windowMonitor = WindowMonitor()
    private var permissionTimer: Timer?

    private var statusMenuItem: NSMenuItem!
    private var grantAccessMenuItem: NSMenuItem!
    private var enabledMenuItem: NSMenuItem!
    private var loginItemMenuItem: NSMenuItem!

    private var isEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: enabledKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: enabledKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            windowMonitor.isEnabled = newValue
            updateUI()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LoginItemManager.enableOnFirstLaunchIfNeeded()

        windowMonitor.isEnabled = isEnabled
        setupStatusItem()

        if AXIsProcessTrusted() {
            windowMonitor.start()
        } else {
            requestAccessibilityPermission()
            startPermissionPolling()
        }

        updateUI()
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        windowMonitor.stop()
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateUI()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()
        menu.delegate = self

        statusMenuItem = NSMenuItem(title: "Status: Starting...", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        grantAccessMenuItem = NSMenuItem(
            title: "Grant Accessibility Access...",
            action: #selector(grantAccessibilityAccess),
            keyEquivalent: ""
        )
        grantAccessMenuItem.target = self
        menu.addItem(grantAccessMenuItem)

        menu.addItem(.separator())

        enabledMenuItem = NSMenuItem(
            title: "Enabled",
            action: #selector(toggleEnabled),
            keyEquivalent: ""
        )
        enabledMenuItem.target = self
        menu.addItem(enabledMenuItem)

        loginItemMenuItem = NSMenuItem(
            title: "Start at Login",
            action: #selector(toggleStartAtLogin),
            keyEquivalent: ""
        )
        loginItemMenuItem.target = self
        menu.addItem(loginItemMenuItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit FullQuit",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func updateUI() {
        let trusted = AXIsProcessTrusted()

        if let button = statusItem.button {
            let symbolName: String
            if !trusted {
                symbolName = "exclamationmark.triangle"
            } else if isEnabled {
                symbolName = "xmark.circle.fill"
            } else {
                symbolName = "xmark.circle"
            }
            button.image = NSImage(
                systemSymbolName: symbolName,
                accessibilityDescription: "FullQuit"
            )
        }

        if !trusted {
            statusMenuItem.title = "Status: Accessibility Required"
        } else if isEnabled {
            statusMenuItem.title = "Status: Active"
        } else {
            statusMenuItem.title = "Status: Paused"
        }

        grantAccessMenuItem.isHidden = trusted
        enabledMenuItem.state = isEnabled ? .on : .off
        loginItemMenuItem.state = LoginItemManager.isEnabled ? .on : .off
    }

    private func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private func startPermissionPolling() {
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            if AXIsProcessTrusted() {
                timer.invalidate()
                self.permissionTimer = nil
                self.windowMonitor.start()
                self.updateUI()
            }
        }
    }

    @objc private func grantAccessibilityAccess() {
        requestAccessibilityPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        startPermissionPolling()
    }

    @objc private func toggleEnabled() {
        isEnabled.toggle()
    }

    @objc private func toggleStartAtLogin() {
        let targetState = !LoginItemManager.isEnabled
        do {
            try LoginItemManager.setEnabled(targetState)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not update Start at Login"
            alert.informativeText = "Move FullQuit.app to /Applications and try again.\n\n\(error.localizedDescription)"
            alert.alertStyle = .warning
            alert.runModal()
        }
        updateUI()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
