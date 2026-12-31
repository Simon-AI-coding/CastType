import AppKit
import ApplicationServices
import Carbon.HIToolbox

extension AXUIElement {
    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }
    func element(_ attribute: String) -> AXUIElement? {
        guard let object = value(attribute), CFGetTypeID(object) == AXUIElementGetTypeID() else { return nil }
        return (object as! AXUIElement)
    }
    var children: [AXUIElement] { (value(kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
    var rect: CGRect? {
        guard let pos = value(kAXPositionAttribute), let size = value(kAXSizeAttribute),
              CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: point, size: extent)
    }
}


final class Client {
    let running: NSRunningApplication
    let app: AXUIElement
    let session: String
    static func isChat(_ proc: NSRunningApplication) -> Bool {
        guard let id = proc.bundleIdentifier else { return false }
        if id == "com.openai.chat" { return true }
        guard id == "com.openai.codex" else { return false }
        let title = proc.localizedName ?? ""
        let file = proc.bundleURL?.deletingPathExtension().lastPathComponent ?? ""
        return [title, file].contains { $0.localizedCaseInsensitiveContains("ChatGPT") }
    }
    init(_ proc: NSRunningApplication) {
        running = proc
        app = AXUIElementCreateApplication(proc.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.4)
        session = "\(proc.processIdentifier)-\(Int(proc.launchDate?.timeIntervalSince1970 ?? 0))"
    }
    var front: Bool {
        !running.isTerminated && running.isActive &&
        NSWorkspace.shared.frontmostApplication?.processIdentifier == running.processIdentifier
    }
    var window: AXUIElement? {
        guard let w = app.element(kAXFocusedWindowAttribute),
              (w.value(kAXRoleAttribute) as? String) == kAXWindowRole,
              (w.value(kAXMinimizedAttribute) as? Bool) != true,
              (w.value(kAXModalAttribute) as? Bool) != true,
              (w.value(kAXSubroleAttribute) as? String) != kAXDialogSubrole,
              (w.value("AXSheets") as? [AXUIElement] ?? []).isEmpty else { return nil }
        return w
    }
    // Inspect command shortcuts only. Never visit the conversation or input field.
    private func commands() -> [Direction: AXUIElement] {
        guard let bar = app.element(kAXMenuBarAttribute) else { return [:] }
        let items = bar.children
        let views = items.filter {
            ["view", "显示", "视图", "显示方式", "檢視", "顯示", "表示"].contains(
                ($0.value(kAXTitleAttribute) as? String ?? "").lowercased())
        }
        for heading in views.isEmpty ? items : views {
            guard let menu = heading.children.first else { continue }
            var actions: [Direction: AXUIElement] = [:]
            for item in menu.children {
                guard let key = item.value(kAXMenuItemCmdCharAttribute) as? String,
                      ["+", "=", "-", "−", "0"].contains(key),
                      let mod = item.value(kAXMenuItemCmdModifiersAttribute) as? NSNumber,
                      let step = Shortcut(character: key, modifiers: mod.intValue).direction else { continue }
                actions[step] = item
            }
            if actions[.increase] != nil && actions[.decrease] != nil { return actions }
        }
        return [:]
    }

    enum Outcome: String { case menu, shortcut, disabled, wait, unknown }
    func apply(_ direction: Direction, to expected: AXUIElement, backgroundMenu: Bool, preferKey: Bool) -> Outcome {
        guard (front || backgroundMenu), !running.isTerminated, AXIsProcessTrusted() else { return .wait }
        // Electron rebuilds the menu. Previously obtained AX elements can silently do nothing.
        let action = preferKey && front ? nil : commands()[direction]
        guard (front || backgroundMenu), let current = window ?? (backgroundMenu ? preferred : nil), CFEqual(expected, current),
              AXIsProcessTrusted(), NSEvent.pressedMouseButtons == 0 else { return .wait }
        if let item = action {
            guard let enabled = item.value(kAXEnabledAttribute) as? Bool else { return .wait }
            if !enabled { return .disabled }
            let result = AXUIElementPerformAction(item, kAXPressAction as CFString)
            if result != .success { return .unknown }
            return .menu
        }
        // Some builds handle the shortcut in the window instead of exposing a menu item.
        // Target the checked application PID only. Never post to the global event stream.
        guard NSEvent.modifierFlags.intersection([.command,.shift,.option,.control]).isEmpty,
              let source = CGEventSource(stateID: .privateState) else { return .wait }
        let code: CGKeyCode
        switch direction {
        case .increase: code = CGKeyCode(kVK_ANSI_Equal)
        case .decrease: code = CGKeyCode(kVK_ANSI_Minus)
        case .reset: code = CGKeyCode(kVK_ANSI_0)
        }
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false),
              front else { return .wait }
        down.flags = direction == .increase ? [.maskCommand, .maskShift] : .maskCommand
        up.flags = down.flags
        down.postToPid(running.processIdentifier)
        up.postToPid(running.processIdentifier)
        return .shortcut
    }
}
