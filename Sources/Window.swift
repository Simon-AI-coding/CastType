import AppKit
import ApplicationServices

extension Desk {
    static func current() -> [Desk] {
        let screens = NSScreen.screens
        guard let first = screens.first else { return [] }
        return screens.compactMap { s in
            guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return nil }
            func flipped(_ frame: CGRect) -> CGRect {
                CGRect(x: frame.minX, y: first.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
            }
            let monitor = Monitor(name: s.localizedName, frame: flipped(s.frame), external: CGDisplayIsBuiltin(id) == 0)
            return Desk(monitor: monitor, usable: flipped(s.visibleFrame), number: id)
        }
    }
}

extension AXUIElement {
    var fullscreen: Bool { value("AXFullScreen") as? Bool == true }
    var minimized: Bool { value(kAXMinimizedAttribute) as? Bool == true }
    var isStandard: Bool {
        guard value(kAXRoleAttribute) as? String == kAXWindowRole, value(kAXModalAttribute) as? Bool != true,
              let bounds = rect, !bounds.isEmpty else { return false }
        let role = value(kAXSubroleAttribute) as? String
        return role == nil || role == kAXStandardWindowSubrole
    }
    @discardableResult func setFlag(_ name: String, _ flag: Bool) -> Bool {
        AXUIElementSetAttributeValue(self, name as CFString, flag ? kCFBooleanTrue : kCFBooleanFalse) == .success
    }
    func place(_ bounds: CGRect) {
        var origin = bounds.origin
        var size = bounds.size
        guard let p = AXValueCreate(.cgPoint, &origin), let s = AXValueCreate(.cgSize, &size) else { return }
        // First shrink if necessary, then move. AppKit can clamp the first resize to the old display.
        if let frame = rect, frame.width > size.width || frame.height > size.height {
            AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, s)
        }
        AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, p)
        AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, s)
        AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, p)
    }
}

extension Client {
    var preferred: AXUIElement? {
        if let w = window, w.isStandard { return w }
        if let w = app.element(kAXMainWindowAttribute), w.isStandard { return w }
        let list = (app.value(kAXWindowsAttribute) as? [AXUIElement] ?? []).filter { $0.isStandard }
        return list.first(where: { !$0.minimized }) ?? list.first
    }
    func raise(_ w: AXUIElement) {
        if !front { running.activate(options: [.activateIgnoringOtherApps]) }
        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
    }
}
