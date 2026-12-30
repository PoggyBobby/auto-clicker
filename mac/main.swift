// Auto Clicker: clicks wherever the mouse is, and taps W then S on a schedule.
// Control+Shift pauses it. Quit from the menu bar icon.
import AppKit
import ApplicationServices

// ---- Settings: change these, then run mac/build.sh ----
let clicksPerSecond = 8.0
let keyHoldSeconds = 0.5       // how long W is held, then S
let keyIntervalSeconds = 40.0  // time from one W+S to the next
let pauseSeconds = 30.0        // how long Control+Shift pauses it
let startDelaySeconds = 5.0    // time to get the mouse in place after opening
// -----------------------------------------------------

let keyW: CGKeyCode = 13
let keyS: CGKeyCode = 1
let clickHoldSeconds = 0.03

// Dry run: prints what it would do, sends no input, and fakes Control+Shift from 10.0s to 10.3s.
let dryRun = CommandLine.arguments.contains("--dry-run")

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let stateLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var timer: DispatchSourceTimer?
    private var activity: NSObjectProtocol?
    private let source = CGEventSource(stateID: .privateState)
    private let launched = ProcessInfo.processInfo.systemUptime

    private var trusted = false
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

        if !dryRun && !AXIsProcessTrusted() { askForPermission() }
    }

    private func askForPermission() {
        // Adds the app to the Accessibility list. macOS only shows its own message the first
        // time, so say what is needed on every launch until the permission is on.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: false] as CFDictionary)
        let alert = NSAlert()
        alert.messageText = "Auto Clicker can't click yet"
        alert.informativeText = "Turn on the switch next to Auto Clicker in Accessibility settings. If the switch is already on, turn it off and on again.\n\nIt starts clicking \(Int(pauseSeconds)) seconds later, wherever your mouse is. Control+Shift pauses it."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Quit")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        } else {
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ note: Notification) { releaseAll() }

    private func tick() {
        let t = now

        if !trusted {
            guard dryRun || AXIsProcessTrusted() else {
                askedForPermission = true
                show("⚠️ Allow", "Turn on Auto Clicker in Accessibility settings")
                return
            }
            trusted = true
            // Right after permission is granted the mouse is still on that switch, so wait longer.
            idleUntil = t + (askedForPermission ? pauseSeconds : startDelaySeconds)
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

        // Keys: W, then S straight after
        if let key = heldKey {
            if t >= keyUpTime {
                releaseKey()
                if key == keyW { press(keyS, t) }
            }
        } else if t >= nextKeys {
            nextKeys = t + keyIntervalSeconds
            press(keyW, t)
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

    private func press(_ key: CGKeyCode, _ t: Double) {
        heldKey = key
        keyUpTime = t + keyHoldSeconds
        sendKey(key, true)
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

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
