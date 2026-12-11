import AppKit
import QuartzCore

struct Weather {
    var amount: Double = 0.5
    var speed: Double = 0.5
    var wind: Double = 0
}

final class SnowView: NSView {
    private var weather = Weather()
    private var timer: Timer?
    private var physics: SnowPhysics
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var lastScan: TimeInterval = 0
    private var spawnBudget: Double = 0
    private var previousCursor: CGPoint?
    private let screen: NSScreen

    init(screen: NSScreen) {
        self.screen = screen
        physics = SnowPhysics(bounds: screen.frame)
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    required init?(coder: NSCoder) { fatalError("Not supported") }
    deinit { timer?.invalidate() }
    func stop() { timer?.invalidate(); timer = nil }
    func clear() { physics.particles.removeAll(); needsDisplay = true }
    func update(_ weather: Weather) { self.weather = weather }

    private func scanSurfaces(now: TimeInterval) {
        let desktopTop = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var surfaces: [SnowSurface] = []
        for item in list {
            guard let number = item[kCGWindowNumber as String] as? Int,
                  let layer = item[kCGWindowLayer as String] as? Int,
                  let dictionary = item[kCGWindowBounds as String] as? [String: Any],
                  let raw = CGRect(dictionaryRepresentation: dictionary as CFDictionary) else { continue }
            let owner = item[kCGWindowOwnerName as String] as? String ?? ""
            let dock = owner == "Dock" && raw.width > 100 && raw.height > 20 && raw.height < 180
            guard layer == 0 || dock else { continue }
            guard raw.width > 80 && raw.height > 40 else { continue }
            let frame = CGRect(x: raw.minX, y: desktopTop - raw.maxY, width: raw.width, height: raw.height)
            guard frame.intersects(screen.frame) else { continue }
            surfaces.append(SnowSurface(id: number, frame: frame, isDock: dock))
        }
        if !surfaces.contains(where: { $0.isDock }) {
            // If Dock does not expose a window, use the screen's reserved Dock edge.
            // Auto-hidden/side Docks fall back to the bottom screen edge.
            let shelfY = max(screen.frame.minY, screen.visibleFrame.minY)
            surfaces.append(SnowSurface(id: -1, frame: CGRect(x: screen.frame.minX, y: shelfY - 1, width: screen.frame.width, height: 1), isDock: true))
        }
        physics.updateSurfaces(surfaces, now: now)
    }
    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, max(0, now - lastTick))
        lastTick = now
        if now - lastScan >= 0.08 { scanSurfaces(now: now); lastScan = now }
        spawnBudget += dt * (10 + weather.amount * 75) * Double(bounds.width / 1440)
        while spawnBudget >= 1 {
            spawnBudget -= 1
            physics.particles.append(SnowParticle(x: CGFloat.random(in: screen.frame.minX...screen.frame.maxX), y: screen.frame.maxY + 8, radius: CGFloat.random(in: 1.2...3.2), fallSpeed: CGFloat(25 + weather.speed * 100) * CGFloat.random(in: 0.75...1.25)))
        }
        let cursor = NSEvent.mouseLocation
        physics.step(dt: CGFloat(dt), wind: CGFloat(weather.wind), cursor: cursor, previousCursor: previousCursor)
        previousCursor = cursor
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)
        let path = NSBezierPath()
        for particle in physics.particles {
            if let support = particle.support,
               let surface = physics.surfaces.first(where: { $0.id == support }),
               !physics.isExposed(surface, x: particle.x) { continue }
            path.appendOval(in: CGRect(x: particle.x - screen.frame.minX - particle.radius, y: particle.y - screen.frame.minY - particle.radius, width: particle.radius * 2, height: particle.radius * 2))
        }
        NSColor.white.withAlphaComponent(0.9).setFill()
        path.fill()
    }
}

final class Overlay: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    init(screen: NSScreen, weather: Weather) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        let snow = SnowView(screen: screen)
        contentView = snow
        snow.update(weather)
        orderFrontRegardless()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var overlays: [Overlay] = []
    private var panel: NSPanel!
    private var toggleButton: NSButton!
    private var stateLabel: NSTextField!
    private var sliders: [NSSlider] = []
    private var noWindButton: NSButton!
    private var noWind = true
    private var enabled = true
    private var sleeping = false
    private var weather = Weather()
    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        if defaults.object(forKey: "amount") != nil {
            weather = Weather(amount: defaults.double(forKey: "amount"), speed: defaults.double(forKey: "speed"), wind: defaults.double(forKey: "wind"))
        }
        noWind = defaults.object(forKey: "noWind") == nil ? true : defaults.bool(forKey: "noWind")
        if noWind { weather.wind = 0 }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "Snowfall")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(showControls)
        statusItem.button?.toolTip = "Snowfall — desktop weather"
        makePanel()
        NotificationCenter.default.addObserver(self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        rebuild()
        if !defaults.bool(forKey: "hasLaunched") || CommandLine.arguments.contains("--show-controls") {
            showControls()
            defaults.set(true, forKey: "hasLaunched")
        }
        if CommandLine.arguments.contains("--smoke-test") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                precondition(self.overlays.count == NSScreen.screens.count)
                precondition(self.overlays.allSatisfy { $0.ignoresMouseEvents && !$0.isOpaque && !$0.canBecomeKey })
                self.toggleSnow()
                precondition(self.overlays.isEmpty)
                self.toggleSnow()
                precondition(self.overlays.count == NSScreen.screens.count)
                print("PASS: display overlays, click-through, pause, and resume")
                NSApp.terminate(nil)
            }
        }
    }
    @objc private func rebuild() {
        overlays.forEach { ($0.contentView as? SnowView)?.stop(); $0.close() }
        overlays.removeAll()
        guard enabled && !sleeping else { return }
        overlays = NSScreen.screens.map { Overlay(screen: $0, weather: weather) }
    }
    @objc private func sleep() { sleeping = true; rebuild() }
    @objc private func wake() { sleeping = false; rebuild() }
    @objc private func showControls() {
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }
    @objc private func toggleSnow() {
        enabled.toggle()
        toggleButton.title = enabled ? "Pause snowfall" : "Let it snow"
        stateLabel.stringValue = enabled ? "SNOW IS FALLING" : "A QUIET MOMENT"
        rebuild()
    }
    @objc private func changeWeather(_ sender: NSSlider) {
        weather = Weather(amount: sliders[0].doubleValue, speed: sliders[1].doubleValue, wind: sliders[2].doubleValue)
        saveAndUpdate()
    }
    @objc private func toggleWind() {
        noWind = noWindButton.state == .on
        sliders[2].isEnabled = !noWind
        if noWind { sliders[2].doubleValue = 0; weather.wind = 0 }
        saveAndUpdate()
    }
    @objc private func clearSnow() {
        overlays.forEach { ($0.contentView as? SnowView)?.clear() }
    }
    private func saveAndUpdate() {
        if noWind { weather.wind = 0; sliders[2].doubleValue = 0 }
        defaults.set(noWind, forKey: "noWind")
        defaults.set(weather.amount, forKey: "amount")
        defaults.set(weather.speed, forKey: "speed")
        defaults.set(weather.wind, forKey: "wind")
        overlays.forEach { ($0.contentView as? SnowView)?.update(weather) }
    }
    @objc private func preset(_ sender: NSButton) {
        switch sender.tag {
        case 0: weather = Weather(amount: 0.18, speed: 0.2, wind: 0.1)
        case 1: weather = Weather(amount: 0.5, speed: 0.5, wind: 0)
        default: weather = Weather(amount: 1, speed: 0.9, wind: 0.7)
        }
        sliders[0].doubleValue = weather.amount
        sliders[1].doubleValue = weather.speed
        sliders[2].doubleValue = weather.wind
        saveAndUpdate()
    }
    @objc private func quit() { NSApp.terminate(nil) }

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .white) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        return field
    }
    private func makePanel() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 610), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.title = "Snowfall"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = NSColor(srgbRed: 0.035, green: 0.075, blue: 0.13, alpha: 1)
        let root = NSView()
        panel.contentView = root
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -32),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 45)
        ])
        let cyan = NSColor(srgbRed: 0.5, green: 0.84, blue: 0.95, alpha: 1)
        stateLabel = label("SNOW IS FALLING", size: 10, weight: .semibold, color: cyan)
        stack.addArrangedSubview(stateLabel)
        stack.addArrangedSubview(label("A little winter.", size: 33, weight: .light))
        stack.addArrangedSubview(label("A softer view of your everyday.", size: 13, color: .secondaryLabelColor))
        let presets = NSStackView()
        presets.spacing = 10
        for (index, title) in ["Flurries", "Snowfall", "Blizzard"].enumerated() {
            let button = NSButton(title: title, target: self, action: #selector(preset(_:)))
            button.bezelStyle = .rounded
            button.tag = index
            presets.addArrangedSubview(button)
        }
        stack.addArrangedSubview(presets)
        for (index, title) in ["Snow density", "Falling speed", "Wind · left to right"].enumerated() {
            let row = NSStackView()
            row.orientation = .vertical
            row.alignment = .leading
            row.spacing = 6
            row.addArrangedSubview(label(title, size: 12, weight: .medium, color: .secondaryLabelColor))
            let values = [weather.amount, weather.speed, weather.wind]
            let slider = NSSlider(value: values[index], minValue: index == 2 ? -1 : 0, maxValue: 1, target: self, action: #selector(changeWeather(_:)))
            slider.isContinuous = true
            slider.widthAnchor.constraint(equalToConstant: 356).isActive = true
            row.addArrangedSubview(slider)
            sliders.append(slider)
            stack.addArrangedSubview(row)
        }
        noWindButton = NSButton(checkboxWithTitle: "No wind · snow falls straight down", target: self, action: #selector(toggleWind))
        noWindButton.state = noWind ? .on : .off
        sliders[2].isEnabled = !noWind
        stack.addArrangedSubview(noWindButton)
        stack.addArrangedSubview(label("Brush snow away with your cursor.\nShake a window sideways to drop its snow.", size: 12, color: .secondaryLabelColor))
        let actions = NSStackView()
        actions.spacing = 12
        toggleButton = NSButton(title: "Pause snowfall", target: self, action: #selector(toggleSnow))
        toggleButton.bezelStyle = .rounded
        toggleButton.controlSize = .large
        toggleButton.contentTintColor = cyan
        actions.addArrangedSubview(toggleButton)
        let clearButton = NSButton(title: "Clear snow", target: self, action: #selector(clearSnow))
        clearButton.bezelStyle = .rounded
        actions.addArrangedSubview(clearButton)
        stack.addArrangedSubview(actions)
        let footer = NSStackView()
        footer.spacing = 18
        footer.addArrangedSubview(label("Always click-through. All your displays.", size: 10, color: .tertiaryLabelColor))
        let quitButton = NSButton(title: "Quit", target: self, action: #selector(quit))
        quitButton.bezelStyle = .inline
        footer.addArrangedSubview(quitButton)
        stack.addArrangedSubview(footer)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
