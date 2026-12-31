import AppKit
import ApplicationServices
import ServiceManagement

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let engine = Session()
    private var item: NSStatusItem!
    private var timer: Timer?
    private var quittingAt: TimeInterval?
    private var menuOpen = false
    private var lastIcon = ""

    func applicationDidFinishLaunching(_ note: Notification) {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
              .filter({ !$0.isTerminated }).count <= 1 else { NSApp.terminate(nil); return }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screensChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        pulse()
    }
    @objc private func screensChanged() { engine.changed(); schedule(0.45) }

    private func schedule(_ seconds: Double) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.pulse() }
        timer?.tolerance = min(0.08, seconds / 5)
    }
    private func pulse() {
        if !menuOpen { engine.tick() }
        let trusted = AXIsProcessTrusted()
        let symbol = !trusted ? "exclamationmark.triangle" :
                     engine.paused ? "pause.circle" : engine.busy ? "tv.fill" : "tv"
        if lastIcon != symbol {
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: "CastType")
            icon?.isTemplate = true
            item.button?.image = icon
            item.button?.imagePosition = .imageLeading
            item.button?.title = " Aa"
            lastIcon = symbol
        }
        item.button?.toolTip = "CastType · " + engine.message
        if let until = quittingAt, !engine.busy || ProcessInfo.processInfo.systemUptime > until {
            if engine.busy {
                let alert = NSAlert()
                alert.messageText = "还有未恢复的设置"
                alert.informativeText = "可以先返回 ChatGPT 让工具继续恢复，或保留恢复记录并退出。"
                alert.addButton(withTitle: "继续运行")
                alert.addButton(withTitle: "保留记录并退出")
                if alert.runModal() == .alertFirstButtonReturn {
                    engine.quitRequested = false
                    quittingAt = nil
                    engine.paused = true
                    schedule(0.5)
                    return
                }
            }
            NSApp.terminate(nil)
            return
        }
        let active = NSWorkspace.shared.frontmostApplication.map(Client.isChat) == true
        let slow = !trusted || !engine.busy || (!active && !engine.adjusting && quittingAt == nil)
        schedule(slow ? 1.0 : 0.22)
    }

    func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
    func menuDidClose(_ menu: NSMenu) { menuOpen = false; schedule(0.25) }
    private func add(_ menu: NSMenu, _ title: String, _ selector: Selector? = nil,
                     _ value: Any? = nil, checked: Bool = false) {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.isEnabled = selector != nil
        item.state = checked ? .on : .off
        item.representedObject = value
        menu.addItem(item)
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, "CastType  ·  " + engine.message)
        if !AXIsProcessTrusted() { add(menu, "打开辅助功能设置…", #selector(permission)) }
        menu.addItem(.separator())
        add(menu, engine.paused ? "继续自动投屏布局" : "暂停并恢复原窗口", #selector(toggle))
        if engine.busy && !engine.paused { add(menu, "重新调整并铺满电视", #selector(refit)) }
        let sizes = NSMenu(title: "字体放大")
        for amount in [0] + Array(stride(from: 100, through: 250, by: 10)) {
            add(sizes, amount == 0 ? "只移动窗口" : "\(amount)%", #selector(size(_:)), amount, checked: engine.amount == amount)
        }
        let zoom = NSMenuItem(title: engine.amount == 0 ? "只调整窗口" : "电视字号 · \(engine.amount)%", action: nil, keyEquivalent: "")
        zoom.submenu = sizes
        menu.addItem(zoom)
        let choices = NSMenu(title: "目标显示器")
        add(choices, "自动识别映湾", #selector(select(_:)), "", checked: engine.selection.isEmpty)
        for desk in Desk.current() where desk.monitor.external {
            add(choices, desk.monitor.name, #selector(select(_:)), desk.key, checked: desk.key == engine.selection)
        }
        let destination = NSMenuItem(title: "目标显示器", action: nil, keyEquivalent: "")
        destination.submenu = choices
        menu.addItem(destination)
        menu.addItem(.separator())
        add(menu, "登录时打开", #selector(login), checked: SMAppService.mainApp.status == .enabled)
        add(menu, "恢复并退出 CastType", #selector(exitCleanly))
    }
    @objc private func permission() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func refit() { engine.refit() }
    @objc private func toggle() { engine.paused.toggle() }
    @objc private func size(_ item: NSMenuItem) {
        if let value = item.representedObject as? Int { engine.amount = value }
    }
    @objc private func select(_ item: NSMenuItem) {
        if let screen = item.representedObject as? String { engine.selection = screen }
    }
    @objc private func login() {
        do {
            switch SMAppService.mainApp.status {
            case .enabled: try SMAppService.mainApp.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try SMAppService.mainApp.register()
            }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { NSAlert(error: error).runModal() }
    }
    @objc private func exitCleanly() {
        engine.quitRequested = true
        quittingAt = ProcessInfo.processInfo.systemUptime + 28
        schedule(0.2)
    }
}

let app = NSApplication.shared
let controller = Controller()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
