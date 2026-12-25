import AppKit
import WebKit
import IOKit.ps

// This local build opts out of WebKit's near-60 preference only where
// the feature is actually present. Never change global WebKit defaults.
@objc private protocol RenderingFeatures {
    @objc(_setEnabled:forFeature:) func configureRendering(_ value: Bool, feature: NSObject)
}
@MainActor private func prepareMotion(_ preferences: WKPreferences) {
    let list = NSSelectorFromString("_features")
    let key = NSSelectorFromString("key")
    guard WKPreferences.responds(to: list),
          preferences.responds(to: #selector(RenderingFeatures.configureRendering(_:feature:))),
          let flags = WKPreferences.perform(list)?.takeUnretainedValue() as? [NSObject] else { return }
    for flag in flags where flag.responds(to: key) {
        if flag.perform(key)?.takeUnretainedValue() as? String == "PreferPageRenderingUpdatesNear60FPSEnabled" {
            (preferences as AnyObject).configureRendering(false, feature: flag)
            return
        }
    }
}

// The backdrop itself never accepts input. Each visible object gets a small,
// non-activating mouse surface between Finder's icon level and normal windows.
final class DesktopPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }

    init(frame: NSRect, wallpaper: Bool) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        let layer = CGWindowLevelForKey(wallpaper ? .desktopWindow : .desktopIconWindow)
        level = .init(rawValue: Int(layer) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        isOpaque = wallpaper
        backgroundColor = wallpaper ? .black : .clear
        ignoresMouseEvents = wallpaper
    }
}

final class OrnamentView: NSView {
    var onTap: (() -> Void)?
    private var pressed: NSPoint?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
    override func draw(_ dirtyRect: NSRect) {
        // Transparent pixels pass through. Fit longer phrases with a narrow capsule.
        NSColor.black.withAlphaComponent(0.012).setFill()
        if bounds.width > bounds.height {
            let radius = bounds.height * 0.5
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        } else {
            NSBezierPath(ovalIn: bounds).fill()
        }
    }
    override func mouseDown(with event: NSEvent) {
        pressed = window?.convertPoint(toScreen: event.locationInWindow)
    }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        guard let origin = pressed, let end = window?.convertPoint(toScreen: event.locationInWindow),
              hypot(end.x - origin.x, end.y - origin.y) <= 6 else { return }
        onTap?()
    }
}

private enum Theme: String, CaseIterable {
    case valentine = "Valentine"
    case fireworks = "Fireworks"
    case lights = "Lights"

    // The old selectedTheme index referred to a different pair of wallpapers.
    private static let preference = "holidayWallpaper"
    static var selected: Theme {
        get { Theme(rawValue: UserDefaults.standard.string(forKey: preference) ?? "") ?? .fireworks }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preference) }
    }
    var title: String {
        switch self {
        case .valentine: "情人节 · 双星"
        case .fireworks: "春节 · 烟花"
        case .lights: "圣诞 · 雪松"
        }
    }
    var page: URL { Bundle.main.url(forResource: rawValue, withExtension: "html")! }
    // The original Christmas page does not include a theme field.
    var messageTag: String? { self == .lights ? nil : rawValue.lowercased() }
    var count: Int {
        switch self {
        case .valentine: 5
        case .fireworks: 4
        case .lights: 13
        }
    }
    var replayTitle: String {
        switch self {
        case .valentine: "重新射箭"
        case .fireworks: "从升空重播"
        case .lights: "重新点亮"
        }
    }
    func targetTitle(_ id: Int) -> String {
        switch (self, id) {
        case (.valentine, 0): return "点亮爱心"
        case (.valentine, 1): return replayTitle
        case (.valentine, 4): return "让两颗星相遇"
        case (.fireworks, 0): return "再放一朵烟花"
        case (.fireworks, 1): return "绽开一朵小烟花"
        case (.lights, 12): return "飘落一片雪花"
        case (.valentine, 2), (.fireworks, 2): return "转动三角陀螺"
        case (.valentine, 3), (.fireworks, 3): return "转动四叶陀螺"
        case (.lights, 0...2): return "转动陀螺"
        case (.lights, 3): return "转动星星"
        case (.lights, 9): return "点亮 γ = 0"
        default: return "点亮代码行"
        }
    }
}

@MainActor final class PresentApp: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    var status: NSStatusItem!
    var backdrop: DesktopPanel!
    var web: WKWebView!
    var surfaces: [Int: DesktopPanel] = [:]
    private var targets: [Int: NSRect] = [:]
    private var paused = false
    private var interactive = true
    private var showEDC = UserDefaults.standard.object(forKey: "showEDC") as? Bool ?? true
    private var loaded = false
    private var selectedDisplay: NSNumber?
    private let screenID = NSDeviceDescriptionKey("NSScreenNumber")
    private let menu = NSMenu()
    private var menuOpen = false
    private var lastRecovery: Date?
    private var theme = Theme.selected
    private var navigation: WKNavigation?
    private var committed = false

    private var displaySleeping = false
    private var sentPower: Int?
    private enum Power: Int { case mains, battery, reduced, suspended }

    private var power: Power {
        if displaySleeping || !backdrop.occlusionState.contains(.visible) { return .suspended }
        let system = ProcessInfo.processInfo
        if system.isLowPowerModeEnabled || system.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
            return .reduced
        }
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let supply = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() {
            return supply as String == kIOPSACPowerValue ? .mains : .battery
        }
        return .battery
    }

    // The user's pause state is independent of temporary display suspension.
    private func observePower() {
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(self, selector: #selector(energyChanged(_:)), name: name, object: nil)
        }
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            center.addObserver(self, selector: #selector(energyChanged(_:)), name: name, object: nil)
        }
        center.addObserver(self, selector: #selector(energyChanged(_:)),
                           name: NSWindow.didChangeOcclusionStateNotification, object: backdrop)
        center.addObserver(self, selector: #selector(scaleChanged(_:)),
                           name: NSWindow.didChangeBackingPropertiesNotification, object: backdrop)
        // The main run loop retains the source for the lifetime of this menu app.
        if let source = IOPSNotificationCreateRunLoopSource({ _ in
            Task { @MainActor in (NSApp.delegate as? PresentApp)?.syncPower() }
        }, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    @objc private func scaleChanged(_ event: Notification) {
        send("refresh")
    }

    // ProcessInfo can post from a background thread. Keep window and web view access on main.
    @objc private nonisolated func energyChanged(_ event: Notification) {
        let name = event.name
        Task { @MainActor [weak self] in
            guard let self else { return }
            if name == NSWorkspace.screensDidSleepNotification { displaySleeping = true }
            if name == NSWorkspace.screensDidWakeNotification { displaySleeping = false }
            syncPower()
        }
    }

    private func syncPower() {
        guard loaded else { return }
        let value = power.rawValue
        guard sentPower != value else { return }
        sentPower = value
        send("power", value)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Optional launch argument for an in-place upgrade on a secondary screen.
        let initialID = UserDefaults.standard.integer(forKey: "initialDisplayID")
        let screens = NSScreen.screens
        guard let screen = screens.first(where: {
            ($0.deviceDescription[screenID] as? NSNumber)?.intValue == initialID
        }) ?? screens.first else { NSApp.terminate(nil); return }
        selectedDisplay = screen.deviceDescription[screenID] as? NSNumber
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let icon = NSImage(systemSymbolName: "gift", accessibilityDescription: "当下即礼物") {
            icon.isTemplate = true
            status.button?.image = icon
        } else { status.button?.title = "✳" }
        status.button?.toolTip = "当下即礼物"
        // Each display can show a copy of the same status button.
        status.button?.target = self
        status.button?.action = #selector(showMenu(_:))
        status.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        buildMenu()
        let configuration = WKWebViewConfiguration()
        prepareMotion(configuration.preferences)
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(self, name: "present")
        backdrop = DesktopPanel(frame: screen.frame, wallpaper: true)
        web = WKWebView(frame: NSRect(origin: .zero, size: screen.frame.size), configuration: configuration)
        web.navigationDelegate = self
        web.autoresizingMask = [.width, .height]
        web.underPageBackgroundColor = .black
        backdrop.contentView = web
        backdrop.alphaValue = 0
        observePower()
        backdrop.orderFrontRegardless()
        loadPage()
    }

    @objc private func showMenu(_ sender: NSStatusBarButton) {
        guard !menuOpen else { return }
        // Sample before menu sizing. The status window can still describe another
        // display or the icon's previous position after the bar has rearranged.
        let mouse = NSEvent.mouseLocation
        let button = sender.window?.convertToScreen(sender.convert(sender.bounds, to: nil))
        let point: NSPoint
        switch NSApp.currentEvent?.type {
        case .keyDown, .keyUp:
            point = button.map { NSPoint(x: $0.midX, y: $0.midY) } ?? mouse
        default:
            point = mouse
        }
        // The topmost row of pixels belongs to this screen's menu bar.
        guard let screen = NSScreen.screens.first(where: {
            NSMouseInRect(point, $0.frame, false)
        }) ?? sender.window?.screen else { return }
        let barHeight = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top,
                            screen.frame.maxY - screen.visibleFrame.maxY)
        let origin = Self.menuOrigin(at: point, button: button, frame: screen.frame,
                                    barHeight: barHeight, width: menu.size.width,
                                    rtl: NSApp.userInterfaceLayoutDirection == .rightToLeft)
        menuOpen = true
        sender.highlight(true)
        defer {
            sender.highlight(false)
            menuOpen = false
            buildMenu()
        }
        menu.popUp(positioning: nil, at: origin, in: nil)
    }

    // All coordinates are AppKit screen points, including on Retina displays.
    private static func menuOrigin(at point: NSPoint, button: NSRect?, frame: NSRect,
                                   barHeight: CGFloat, width: CGFloat, rtl: Bool) -> NSPoint {
        let center = button.flatMap { $0.contains(point) ? $0.midX : nil } ?? point.x
        let left = max(frame.minX + 6, min(center - width / 2, frame.maxX - width - 6))
        let top = min(frame.maxY - barHeight, point.y)
        return NSPoint(x: round(rtl ? left + width : left), y: top - 2)
    }

    @objc func loadPage() {
        loaded = false
        committed = false
        navigation = nil
        targets.removeAll()
        synchronize()
        buildMenu()
        let page = theme.page
        // Apply the saved choice before the first frame, including a paused launch.
        let scripts = web.configuration.userContentController
        scripts.removeAllUserScripts()
        let initialPower = power.rawValue
        sentPower = initialPower
        scripts.addUserScript(.init(source: "window.presentShowEDC = \(showEDC); window.presentPower = \(initialPower);",
                                    injectionTime: .atDocumentStart, forMainFrameOnly: true))
        navigation = web.loadFileURL(page, allowingReadAccessTo: page)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let navigation, navigation === self.navigation else { return }
        committed = true
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        decisionHandler(url?.standardizedFileURL == theme.page.standardizedFileURL ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        committed = false
        navigation = nil
        targets.removeAll()
        synchronize()
        loaded = false
        buildMenu()
        if let lastRecovery, Date().timeIntervalSince(lastRecovery) < 10 { return }
        lastRecovery = Date()
        loadPage()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        guard backdrop != nil else { return }
        moveToScreen()
    }
    private func moveToScreen() {
        let screens = NSScreen.screens
        guard let screen = screens.first(where: {
            $0.deviceDescription[screenID] as? NSNumber == selectedDisplay
        }) ?? screens.first else { return }
        selectedDisplay = screen.deviceDescription[screenID] as? NSNumber
        targets.removeAll()
        synchronize()
        backdrop.setFrame(screen.frame, display: true)
        buildMenu()
        send("refresh")
        syncPower()
    }

    // CSS viewport points already match AppKit points, including Retina.
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard committed, message.name == "present", message.frameInfo.isMainFrame, message.webView === web,
              let state = message.body as? [String: Any],
              state["theme"] as? String == theme.messageTag,
              let nextPause = state["paused"] as? Bool,
              let points = state["items"] as? [[Int]], points.count <= theme.count else { return }
        let change = !loaded || nextPause != paused
        paused = nextPause
        if !loaded {
            loaded = true
            backdrop.alphaValue = 1
            syncPower()
        }
        let area = backdrop.frame
        targets.removeAll(keepingCapacity: true)
        for p in points where (p.count == 4 || p.count == 5) && (0..<theme.count).contains(p[0]) {
            let r = CGFloat(p[3]), x = area.minX + CGFloat(p[1]), y = area.maxY - CGFloat(p[2])
            guard r >= 8 && r <= 128, area.contains(NSPoint(x: x, y: y)) else { continue }
            let dx = p.count == 5 ? CGFloat(p[4]) : 0
            // The page supplies the horizontal extension in the same CSS points as r.
            let maxExtension: CGFloat = switch (theme, p[0]) {
            case (.lights, 9): 3*r + 2
            case (.lights, 12), (.fireworks, 1), (.valentine, 4): 11*r + 2
            default: 0
            }
            guard dx >= 0 && dx <= maxExtension else { continue }
            targets[p[0]] = NSRect(x: x-r-dx, y: y-r, width: 2*(r+dx), height: 2*r)
        }
        synchronize()
        if change { buildMenu() }
    }

    private func synchronize() {
        for (id,panel) in surfaces where !interactive || targets[id] == nil {
            if panel.isVisible { panel.orderOut(nil) }
        }
        if !interactive { return }
        for (id,frame) in targets {
            if surfaces[id] == nil {
                let panel = DesktopPanel(frame: frame, wallpaper: false)
                let view = OrnamentView(frame: NSRect(origin: .zero, size: frame.size))
                view.autoresizingMask = [.width,.height]
                view.onTap = { [weak self] in self?.send("hit", id) }
                panel.contentView = view
                surfaces[id] = panel
            }
            guard let panel = surfaces[id] else { continue }
            if frame != panel.frame { panel.setFrame(frame, display: true) }
            if !panel.isVisible {
                panel.title = theme.targetTitle(id)
                panel.orderFrontRegardless()
            }
        }
    }

    func send(_ action: String, _ id: Int = 0) {
        guard loaded else { return }
        web.callAsyncJavaScript("return window.presentControl(action, id)",
                                arguments: ["action":action, "id":id], in: nil, in: .page, completionHandler: nil)
    }

    @discardableResult private func item(_ title: String, _ selector: Selector, in list: NSMenu,
                                         tag: Int = 0, checked: Bool = false) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        row.target = self
        row.tag = tag
        row.state = checked ? .on : .off
        list.addItem(row)
        return row
    }
    private func buildMenu() {
        guard !menuOpen else { return }
        menu.removeAllItems()
        menu.addItem(NSMenuItem.sectionHeader(title: "当下即礼物"))
        for choice in Theme.allCases {
            item(choice.title, #selector(chooseTheme(_:)), in: menu,
                 checked: choice == theme).representedObject = choice.rawValue
        }
        menu.addItem(.separator())
        if loaded {
            switch theme {
            case .valentine, .fireworks:
                item(theme.targetTitle(0), #selector(activate(_:)), in: menu, tag: 0)
            case .lights:
                item(theme.targetTitle(3), #selector(activate(_:)), in: menu, tag: 3)
            }
            item(theme.replayTitle, #selector(replay), in: menu)
            item(paused ? "继续播放" : "暂停动画", #selector(playPause), in: menu)
            menu.addItem(.separator())
            item("显示 EDC", #selector(toggleEDC), in: menu, checked: showEDC)
            item("允许桌面互动", #selector(toggleClicks), in: menu, checked: interactive)
            if NSScreen.screens.count > 1 {
                let list = NSMenu()
                for screen in NSScreen.screens {
                    guard let id = screen.deviceDescription[screenID] as? NSNumber else {continue}
                    item(screen.localizedName, #selector(displayOn(_:)), in: list, tag: id.intValue,
                         checked: id == (selectedDisplay ?? NSScreen.screens.first?.deviceDescription[screenID] as? NSNumber))
                }
                let monitors = NSMenuItem(title: "显示器", action: nil, keyEquivalent: "")
                monitors.submenu = list
                menu.addItem(monitors)
            }
        } else { item("重新载入壁纸", #selector(loadPage), in: menu) }
        menu.addItem(.separator())
        item("退出并恢复桌面", #selector(quit), in: menu).keyEquivalent = "q"
    }
    @objc func chooseTheme(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String,
              let next = Theme(rawValue: value), next != theme else { return }
        theme = next
        Theme.selected = next
        loadPage()
    }
    @objc func activate(_ sender: NSMenuItem) { send("hit", sender.tag) }
    @objc func replay() { send("replay") }
    @objc func playPause() { send("pause") }
    @objc func toggleEDC() {
        showEDC.toggle()
        UserDefaults.standard.set(showEDC, forKey: "showEDC")
        send("edc", showEDC ? 1 : 0)
        buildMenu()
    }
    @objc func toggleClicks() { interactive.toggle(); synchronize(); buildMenu() }
    @objc func displayOn(_ sender: NSMenuItem) { selectedDisplay = NSNumber(value: sender.tag); moveToScreen() }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = PresentApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
