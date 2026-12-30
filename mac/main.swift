// Auto Clicker: clicks wherever the mouse is, and taps S then W on a schedule.
// Control+Shift pauses it. Quit from the menu bar icon.
import AppKit
import ApplicationServices

// ---- Settings ----
// Change one without rebuilding, which would reset the app's permission. For example:
//   defaults write io.github.poggybobby.autoclicker wHoldSeconds -float 0.4
// then quit and reopen the app. "defaults delete" with the same names puts it back.
func setting(_ name: String, _ standard: Double) -> Double {
    let saved = UserDefaults.standard.double(forKey: name)
    return saved > 0 ? saved : standard
}
let clicksPerSecond = setting("clicksPerSecond", 8)
let sHoldSeconds = setting("sHoldSeconds", 0.25)            // S goes first
let wHoldSeconds = setting("wHoldSeconds", 0.35)            // then W straight after
let keyIntervalSeconds = setting("keyIntervalSeconds", 40)  // time from one S+W to the next
let pauseSeconds = setting("pauseSeconds", 30)              // how long Control+Shift pauses it
let startDelaySeconds = setting("startDelaySeconds", 5)     // time to get the mouse in place after opening
// -----------------------------------------------------

let keyW: CGKeyCode = 13
let keyS: CGKeyCode = 1
let clickHoldSeconds = 0.03

// Dry run: prints what it would do, sends no input, and fakes Control+Shift from 10.0s to 10.3s.
let dryRun = CommandLine.arguments.contains("--dry-run")

// Since macOS 27.3 people can allow an app to control only some apps, and AXIsProcessTrusted() can
// say yes when clicking is still blocked. So ask about sending input, or about all apps.
// These two names are looked up by hand so the app still builds and runs on older macOS.
enum Access {
    private static func constant(_ name: String) -> CFString? {
        guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
        return p.assumingMemoryBound(to: Optional<Unmanaged<CFString>>.self).pointee?.takeUnretainedValue()
    }
    private static let target = constant("kAXTrustedCheckOptionTargetBundleIdentifier")
    private static let allApps = constant("kAXTrustedCheckTargetAllApplications")

    private static func trustedForAllApps(prompt: Bool) -> Bool {
        var options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt]
        if let target, let allApps { options[target as String] = allApps }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static var granted: Bool {
        if CGPreflightPostEventAccess() { return true }
        return target != nil && allApps != nil && trustedForAllApps(prompt: false)
    }
    // macOS 27.3 moved this permission to a page with a new name.
    static var steps: String {
        allApps != nil
            ? "In System & App Protection Override, choose Auto Clicker and turn on \"Control Your Entire Mac and All Apps\"."
            : "In Accessibility settings, turn on the switch next to Auto Clicker. If it is already on, turn it off and on again."
    }
    static func request() { _ = trustedForAllApps(prompt: true) }
    static var report: String {
        "send input: \(CGPreflightPostEventAccess()), old check: \(AXIsProcessTrusted()), all-apps check available: \(target != nil && allApps != nil), all apps: \(trustedForAllApps(prompt: false))"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let stateLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var timer: DispatchSourceTimer?
    private var activity: NSObjectProtocol?
    private let source = CGEventSource(stateID: .privateState)
    private let launched = ProcessInfo.processInfo.systemUptime

    private var trusted = false
    private var nextAccessCheck = 0.0
    private var askedForPermission = false
    private var idleUntil = 0.0
    private var userPaused = false
    private var nextClick = 0.0
    private var mouseDownAt: CGPoint?
    private var mouseUpTime = 0.0
    private var nextKeys = 0.0
    private var heldKey: CGKeyCode?
    private var keyUpTime = 0.0
    private var lastTitle = ""

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.autoenablesItems = false
        stateLine.isEnabled = false
        menu.addItem(stateLine)
        let hint = NSMenuItem(title: "Control+Shift pauses for \(Int(pauseSeconds)) seconds", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Auto Clicker", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        // Keep macOS from slowing the timer down in the background.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "Clicking")

        let t = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        t.schedule(deadline: .now(), repeating: .milliseconds(10), leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t

        if !dryRun && !Access.granted { askForPermission() }
    }

    private func askForPermission() {
        // macOS only shows its own message the first time, so say what is needed on every launch.
        let alert = NSAlert()
        alert.messageText = "Auto Clicker can't click yet"
        alert.informativeText = Access.steps + "\n\nIt starts clicking \(Int(pauseSeconds)) seconds later, wherever your mouse is. Control+Shift pauses it."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Quit")
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            Access.request()
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        } else {
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ note: Notification) { releaseAll() }

    private func tick() {
        let t = now

        if !dryRun && t >= nextAccessCheck {
            nextAccessCheck = t + 1
            let granted = Access.granted
            if granted && !trusted {
                // Right after permission is granted the mouse is still on that switch, so wait longer.
                idleUntil = t + (askedForPermission ? pauseSeconds : startDelaySeconds)
                askedForPermission = false
            }
            if !granted { askedForPermission = true; releaseAll() }
            trusted = granted
        }
        if dryRun && !trusted { trusted = true; idleUntil = t + startDelaySeconds }
        guard trusted else {
            show("⚠️ Allow", "Not allowed to click yet")
            return
        }

        if hotkeyDown(t) {
            if !userPaused { log("paused") }
            userPaused = true
            idleUntil = t + pauseSeconds
            releaseAll()
        }
        if t < idleUntil {
            let left = Int((idleUntil - t).rounded(.up))
            show(userPaused ? "⏸ \(left)" : "▶ \(left)", userPaused ? "Paused, back in \(left)s" : "Starting in \(left)s")
            return
        }
        if userPaused { log("resumed") }
        userPaused = false
        show("🖱 ON", "Running")

        // Mouse
        if mouseDownAt != nil, t >= mouseUpTime { mouseUp() }
        if mouseDownAt == nil, t >= nextClick {
            mouseDown()
            mouseUpTime = t + clickHoldSeconds
            let step = 1 / clicksPerSecond
            nextClick = nextClick + step > t ? nextClick + step : t + step
        }

        // Keys: S, then W straight after
        if let key = heldKey {
            if t >= keyUpTime {
                releaseKey()
                if key == keyS { press(keyW) }
            }
        } else if t >= nextKeys {
            nextKeys = t + keyIntervalSeconds
            press(keyS)
        }
    }

    private func hotkeyDown(_ t: Double) -> Bool {
        if dryRun { return (10.0...10.3).contains(t - launched) }
        // Hardware state only, so the app's own input can never trigger it.
        return CGEventSource.flagsState(.hidSystemState).isSuperset(of: [.maskControl, .maskShift])
    }

    private func mouseDown() {
        guard let p = CGEvent(source: nil)?.location else { return }
        mouseDownAt = p
        sendMouse(.leftMouseDown, p)
    }

    private func mouseUp() {
        guard let p = mouseDownAt else { return }
        mouseDownAt = nil
        // Release where the mouse is now, so a moving mouse is not pulled back.
        sendMouse(.leftMouseUp, CGEvent(source: nil)?.location ?? p)
    }

    private func sendMouse(_ type: CGEventType, _ p: CGPoint) {
        log(type == .leftMouseDown ? "click down" : "click up")
        guard !dryRun, let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
        e.flags = []
        e.setIntegerValueField(.mouseEventClickState, value: 1)
        e.post(tap: .cghidEventTap)
    }

    private func press(_ key: CGKeyCode) {
        heldKey = key
        sendKey(key, true)
        keyUpTime = now + (key == keyS ? sHoldSeconds : wHoldSeconds)
    }

    private func releaseKey() {
        guard let key = heldKey else { return }
        heldKey = nil
        sendKey(key, false)
    }

    private func sendKey(_ key: CGKeyCode, _ down: Bool) {
        log("\(key == keyW ? "W" : "S") \(down ? "down" : "up")")
        guard !dryRun, let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        e.flags = []
        e.post(tap: .cghidEventTap)
    }

    private func releaseAll() { mouseUp(); releaseKey() }

    private func show(_ title: String, _ line: String) {
        guard title != lastTitle else { return }
        lastTitle = title
        statusItem.button?.title = title
        stateLine.title = line
    }

    private func log(_ s: String) {
        guard dryRun else { return }
        print(String(format: "%.2f %@", now - launched, s))
        fflush(stdout)
    }
}

if CommandLine.arguments.contains("--check-access") {
    print(Access.report)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
