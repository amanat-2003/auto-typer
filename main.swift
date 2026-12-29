import Cocoa
import ApplicationServices
import Carbon.HIToolbox

final class AutoTyperState {
    private let lock = NSLock()
    private var _isRunning = false
    private var _shouldStop = false

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isRunning
    }

    var shouldStop: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _shouldStop
    }

    func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if _isRunning { return false }
        _isRunning = true
        _shouldStop = false
        return true
    }

    func requestStop() {
        lock.lock()
        _shouldStop = true
        lock.unlock()
    }

    func finish() {
        lock.lock()
        _isRunning = false
        _shouldStop = false
        lock.unlock()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSTextViewDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var textView: NSTextView!
    private var statusLabel: NSTextField!
    private var charCountLabel: NSTextField!
    private var accessLabel: NSTextField!
    private var accessButton: NSButton!
    private var delayPopup: NSPopUpButton!
    private var speedSlider: NSSlider!
    private var speedLabel: NSTextField!
    private var jitterCheckbox: NSButton!
    private var onTopCheckbox: NSButton!
    private var startButton: NSButton!
    private var stopButton: NSButton!
    private var clearButton: NSButton!
    private var progressBar: NSProgressIndicator!

    private let state = AutoTyperState()
    private var globalKeyMonitor: Any?
    private var accessTimer: Timer?
    private var selectedDelaySeconds: Int = 3
    private var typingDelayMs: Double = 15.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildWindow()
        installGlobalEscMonitor()
        updateAccessStatus()
        accessTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.updateAccessStatus()
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.requestStop()
        accessTimer?.invalidate()
        if let monitor = globalKeyMonitor {
            NSEvent.removeMonitor(monitor)
            globalKeyMonitor = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    // Standard menu bar so Cmd+C / Cmd+V / Cmd+A / Cmd+Z work inside the message box.
    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit AutoTyper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    private func buildWindow() {
        let frame = NSRect(x: 0, y: 0, width: 520, height: 420)
        window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "AutoTyper"
        window.minSize = NSSize(width: 440, height: 340)
        window.level = .floating
        window.center()
        window.delegate = self

        let contentView = NSView(frame: frame)
        window.contentView = contentView

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: contentView.topAnchor),
            root.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])

        // Header row: label + character count
        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .firstBaseline
        headerRow.distribution = .fill
        let titleLabel = NSTextField(labelWithString: "Message to type:")
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        charCountLabel = NSTextField(labelWithString: "0 chars")
        charCountLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        charCountLabel.textColor = .secondaryLabelColor
        let headerSpacer = NSView()
        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(headerSpacer)
        headerRow.addArrangedSubview(charCountLabel)
        root.addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Multi-line text box
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        textView = NSTextView()
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = self
        scrollView.documentView = textView

        root.addArrangedSubview(scrollView)
        scrollView.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true
        scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true

        // Controls row 1: countdown delay + keep on top + jitter
        let delayRow = NSStackView()
        delayRow.orientation = .horizontal
        delayRow.alignment = .centerY
        delayRow.spacing = 12

        let delayLabel = NSTextField(labelWithString: "Start delay:")
        delayLabel.font = .systemFont(ofSize: 12)
        delayPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        delayPopup.addItems(withTitles: ["0s", "1s", "2s", "3s", "5s", "10s"])
        delayPopup.selectItem(withTitle: "3s")
        delayPopup.target = self
        delayPopup.action = #selector(delayChanged)

        jitterCheckbox = NSButton(checkboxWithTitle: "Natural variance", target: nil, action: nil)
        jitterCheckbox.font = .systemFont(ofSize: 12)
        jitterCheckbox.state = .off

        onTopCheckbox = NSButton(checkboxWithTitle: "Keep on top", target: self, action: #selector(toggleOnTop))
        onTopCheckbox.font = .systemFont(ofSize: 12)
        onTopCheckbox.state = .on

        delayRow.addArrangedSubview(delayLabel)
        delayRow.addArrangedSubview(delayPopup)
        delayRow.addArrangedSubview(jitterCheckbox)
        delayRow.addArrangedSubview(onTopCheckbox)
        root.addArrangedSubview(delayRow)

        // Controls row 2: typing speed slider
        let speedRow = NSStackView()
        speedRow.orientation = .horizontal
        speedRow.alignment = .centerY
        speedRow.spacing = 10

        let speedTitle = NSTextField(labelWithString: "Delay/key:")
        speedTitle.font = .systemFont(ofSize: 12)
        speedSlider = NSSlider(value: typingDelayMs, minValue: 1, maxValue: 150, target: self, action: #selector(speedChanged))
        speedSlider.isContinuous = true
        speedSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true

        speedLabel = NSTextField(labelWithString: formatSpeed(typingDelayMs))
        speedLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        speedLabel.textColor = .secondaryLabelColor
        speedLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true

        speedRow.addArrangedSubview(speedTitle)
        speedRow.addArrangedSubview(speedSlider)
        speedRow.addArrangedSubview(speedLabel)
        root.addArrangedSubview(speedRow)
        speedRow.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Accessibility permission row
        let accessRow = NSStackView()
        accessRow.orientation = .horizontal
        accessRow.alignment = .centerY
        accessRow.spacing = 8
        accessLabel = NSTextField(labelWithString: "Checking Accessibility permission…")
        accessLabel.font = .systemFont(ofSize: 11)
        accessButton = NSButton(title: "Grant Access…", target: self, action: #selector(requestAccess))
        accessButton.bezelStyle = .rounded
        accessButton.controlSize = .small
        accessRow.addArrangedSubview(accessLabel)
        accessRow.addArrangedSubview(accessButton)
        root.addArrangedSubview(accessRow)

        // Progress bar
        progressBar = NSProgressIndicator()
        progressBar.style = .bar
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.doubleValue = 0
        root.addArrangedSubview(progressBar)
        progressBar.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Action buttons row
        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10

        startButton = NSButton(title: "Start", target: self, action: #selector(startTyping))
        startButton.bezelStyle = .rounded
        startButton.bezelColor = .systemGreen
        startButton.font = .systemFont(ofSize: 13, weight: .semibold)
        startButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true

        stopButton = NSButton(title: "Stop (Esc)", target: self, action: #selector(stopTyping))
        stopButton.bezelStyle = .rounded
        stopButton.bezelColor = .systemRed
        stopButton.font = .systemFont(ofSize: 13, weight: .semibold)
        stopButton.isEnabled = false
        stopButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 106).isActive = true

        clearButton = NSButton(title: "Clear", target: self, action: #selector(clearText))
        clearButton.bezelStyle = .rounded

        let hintSpacer = NSView()
        hintSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        statusLabel = NSTextField(labelWithString: "Ready")
        statusLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.alignment = .right

        buttonRow.addArrangedSubview(startButton)
        buttonRow.addArrangedSubview(stopButton)
        buttonRow.addArrangedSubview(clearButton)
        buttonRow.addArrangedSubview(hintSpacer)
        buttonRow.addArrangedSubview(statusLabel)
        root.addArrangedSubview(buttonRow)
        buttonRow.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Tip footer
        let tip = NSTextField(labelWithString: "Tip: Paste your text above, click Start, then click inside your target text box during the countdown.")
        tip.font = .systemFont(ofSize: 11)
        tip.textColor = .tertiaryLabelColor
        tip.lineBreakMode = .byWordWrapping
        root.addArrangedSubview(tip)
        tip.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true
    }

    private func installGlobalEscMonitor() {
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape) {
                DispatchQueue.main.async {
                    self?.stopTyping()
                }
            }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape), self?.state.isRunning == true {
                self?.stopTyping()
                return nil
            }
            return event
        }
    }

    func textDidChange(_ notification: Notification) {
        updateCharCount()
    }

    private func updateCharCount() {
        let count = textView.string.count
        charCountLabel.stringValue = "\(count) char\(count == 1 ? "" : "s")"
    }

    private func formatSpeed(_ ms: Double) -> String {
        let rounded = Int(ms.rounded())
        let wpm = max(1, Int((60000.0 / (max(1.0, ms) * 5.0)).rounded()))
        return "\(rounded) ms  (~\(wpm) WPM)"
    }

    @objc private func delayChanged() {
        guard let title = delayPopup.selectedItem?.title,
              let value = Int(title.replacingOccurrences(of: "s", with: "")) else { return }
        selectedDelaySeconds = value
    }

    @objc private func speedChanged() {
        typingDelayMs = speedSlider.doubleValue
        speedLabel.stringValue = formatSpeed(typingDelayMs)
    }

    @objc private func toggleOnTop() {
        window.level = (onTopCheckbox.state == .on) ? .floating : .normal
    }

    @objc private func clearText() {
        guard !state.isRunning else { return }
        textView.string = ""
        progressBar.doubleValue = 0
        statusLabel.stringValue = "Ready"
        updateCharCount()
    }

    private func isAccessibilityTrusted() -> Bool {
        return AXIsProcessTrusted()
    }

    private func updateAccessStatus() {
        if isAccessibilityTrusted() {
            accessLabel.stringValue = "Accessibility: Granted (ready to send keys)"
            accessLabel.textColor = .systemGreen
            accessButton.isHidden = true
        } else {
            accessLabel.stringValue = "Accessibility permission required to send keys."
            accessLabel.textColor = .systemOrange
            accessButton.isHidden = false
        }
    }

    @objc private func requestAccess() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func startTyping() {
        let rawText = textView.string
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        guard !normalized.isEmpty else {
            statusLabel.stringValue = "Enter text first"
            return
        }

        if !isAccessibilityTrusted() {
            requestAccess()
            statusLabel.stringValue = "Enable Accessibility"
            return
        }

        guard state.begin() else { return }

        let countdown = selectedDelaySeconds
        let delayMs = typingDelayMs
        let useJitter = (jitterCheckbox.state == .on)
        let characters = Array(normalized)
        let total = characters.count

        startButton.isEnabled = false
        stopButton.isEnabled = true
        clearButton.isEnabled = false
        textView.isEditable = false
        progressBar.minValue = 0
        progressBar.maxValue = Double(max(1, total))
        progressBar.doubleValue = 0

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            // Countdown phase (checked in 100ms increments for instant Stop response)
            if countdown > 0 {
                let totalTicks = countdown * 10
                for tick in 0..<totalTicks {
                    if self.state.shouldStop {
                        self.finishUI(status: "Stopped during countdown", typed: 0, total: total)
                        return
                    }
                    let remaining = (totalTicks - tick + 9) / 10
                    if tick % 10 == 0 {
                        DispatchQueue.main.async {
                            self.statusLabel.stringValue = "Starting in \(remaining)s…"
                        }
                    }
                    usleep(100_000)
                }
            }

            let source = CGEventSource(stateID: .hidSystemState)
            var typed = 0

            for ch in characters {
                if self.state.shouldStop {
                    self.finishUI(status: "Stopped at \(typed)/\(total)", typed: typed, total: total)
                    return
                }

                self.sendCharacter(ch, source: source)
                typed += 1

                if typed % 3 == 0 || typed == total {
                    let current = typed
                    DispatchQueue.main.async {
                        self.progressBar.doubleValue = Double(current)
                        self.statusLabel.stringValue = "Typing \(current)/\(total)…"
                    }
                }

                let sleepMs: Double
                if useJitter {
                    sleepMs = delayMs * Double.random(in: 0.7...1.35)
                } else {
                    sleepMs = delayMs
                }
                self.interruptibleSleep(milliseconds: sleepMs)
            }

            self.finishUI(status: "Done (\(total) chars)", typed: total, total: total)
        }
    }

    @objc private func stopTyping() {
        guard state.isRunning else { return }
        state.requestStop()
        statusLabel.stringValue = "Stopping…"
    }

    private func finishUI(status: String, typed: Int, total: Int) {
        state.finish()
        DispatchQueue.main.async {
            self.startButton.isEnabled = true
            self.stopButton.isEnabled = false
            self.clearButton.isEnabled = true
            self.textView.isEditable = true
            self.progressBar.doubleValue = Double(typed)
            self.statusLabel.stringValue = status
        }
    }

    private func interruptibleSleep(milliseconds: Double) {
        var remainingUs = Int64((milliseconds * 1000.0).rounded())
        while remainingUs > 0 {
            if state.shouldStop { return }
            let chunk = min(remainingUs, 20_000)
            usleep(useconds_t(chunk))
            remainingUs -= chunk
        }
    }

    private func sendSpecialKey(_ keyCode: CGKeyCode, source: CGEventSource?) {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.post(tap: .cghidEventTap)
        usleep(1000)
        up.post(tap: .cghidEventTap)
    }

    private func sendCharacter(_ ch: Character, source: CGEventSource?) {
        if ch == "\n" {
            sendSpecialKey(CGKeyCode(kVK_Return), source: source)
            return
        }
        if ch == "\t" {
            sendSpecialKey(CGKeyCode(kVK_Tab), source: source)
            return
        }
        if ch == " " {
            sendSpecialKey(CGKeyCode(kVK_Space), source: source)
            return
        }

        let utf16 = Array(String(ch).utf16)
        guard !utf16.isEmpty else { return }
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
            return
        }
        down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        down.post(tap: .cghidEventTap)
        usleep(800)
        up.post(tap: .cghidEventTap)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
