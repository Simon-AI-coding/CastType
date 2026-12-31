import AppKit
import ApplicationServices

struct Visit: Codable {
    var session: String
    var home: Home
    var originalPercent: Int?
    var target: String
}

// A visit starts on a stable, extended TV connection. Never fight the user's window moves.
final class Session {
    private let defaults = UserDefaults.standard
    private(set) var visit: Visit?
    private var client: Client?
    private var managed: AXUIElement?
    private var geometry = ""
    private var settle = Settle()
    private var readyAfter: TimeInterval = 0
    private var attempts = 0
    private var stagingAttempts = 0
    private var restoring = false
    private var positioned = false
    private var raised = false
    private var enteredFullscreen = false
    private var wasMinimized = false
    private let reader = ZoomReader()
    private var zoom = ZoomPlan()
    private var verifiedGoal: Int?
    var adjusting: Bool { restoring || zoom.isPending || (visit != nil && verifiedGoal == nil) }
    private var pendingTarget: CGRect?
    private var clock: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var quitRequested = false
    var message = "正在检测显示器" {
        didSet {
            guard message != oldValue else { return }
            defaults.set(message, forKey: "status")
        }
    }
    var paused: Bool {
        get { defaults.bool(forKey: "paused") }
        set { defaults.set(newValue, forKey: "paused"); changed() }
    }
    var selection: String {
        get { defaults.string(forKey: "target") ?? "" }
        set { defaults.set(newValue, forKey: "target"); changed() }
    }
    var amount: Int {
        get { defaults.object(forKey: "targetPercent") as? Int ?? 180 }
        set {
            defaults.set(newValue, forKey: "targetPercent")
            verifiedGoal = nil
            settle.reset()
            zoom = ZoomPlan()
        }
    }
    var busy: Bool { visit != nil || pendingTarget != nil }

    init() {
        if let data = defaults.data(forKey: "visit") { visit = try? JSONDecoder().decode(Visit.self, from: data) }
        // Migrate a running 1.0 session only. All new visits measure their own baseline.
        if visit != nil, visit?.originalPercent == nil, defaults.object(forKey: "initialPercent") != nil {
            visit?.originalPercent = defaults.integer(forKey: "initialPercent")
            save()
            defaults.removeObject(forKey: "initialPercent")
        }
    }
    private func save() {
        if let visit, let data = try? JSONEncoder().encode(visit) {
            defaults.set(data, forKey: "visit")
        } else if visit == nil { defaults.removeObject(forKey: "visit") }
    }
    func changed() {
        readyAfter = clock + 0.8
        settle.reset()
        pendingTarget = nil
        attempts = 0
        stagingAttempts = 0
        positioned = false
        verifiedGoal = nil
        zoom = ZoomPlan()
    }
    func refit() {
        raised = false
        changed()
    }
    func forget() {
        visit = nil
        managed = nil
        restoring = false
        raised = false
        enteredFullscreen = false
        wasMinimized = false
        save()
        changed()
    }
    private func hold(_ seconds: Double) { readyAfter = clock + seconds }
    private func targetDesk(_ desks: [Desk]) -> Desk? {
        let candidates = desks.filter { $0.monitor.matches(selection) }
        guard candidates.count == 1, let tv = candidates.first,
              CGDisplayIsInMirrorSet(tv.number) == 0 else { return nil }
        return tv
    }

    func tick() {
        guard AXIsProcessTrusted() else { message = "等待辅助功能授权"; return }
        let desks = Desk.current()
        guard !desks.isEmpty else { return }
        let topology = desks.map { "\($0.number)-\($0.key)-\($0.monitor.frame)" }.joined(separator: "|")
        if topology != geometry {
            geometry = topology
            changed()
        }
        if clock < readyAfter { return }
        let tv = (paused || quitRequested) ? nil : targetDesk(desks)
        if tv == nil && visit == nil && !enteredFullscreen && !wasMinimized {
            if paused { message = "已暂停，原窗口不受影响" }
            else if desks.contains(where: { $0.monitor.matches(selection) }) { message = "请选择一台扩展显示器" }
            else { message = "等待映湾投屏" }
            return
        }
        let workspace = NSWorkspace.shared
        let selected = workspace.runningApplications.first(where: { Client.isChat($0) && !$0.isTerminated })
        guard let proc = selected else {
            client = nil
            managed = nil
            if visit != nil && tv == nil { message = "等待 ChatGPT 打开后恢复字号"; return }
            message = "等待打开 ChatGPT"
            return
        }
        if client?.running.processIdentifier != proc.processIdentifier || client?.running.isTerminated != false {
            client = Client(proc)
            managed = nil
            changed()
            return
        }
        guard let c = client else { return }
        if let previous = visit, previous.session != c.session {
            // A new process has new windows. Never move an unrelated one to the old position.
            visit?.session = c.session
            save()
            if tv == nil { managed = nil }
        }
        if NSEvent.pressedMouseButtons != 0 { settle.reset(); hold(0.3); return }
        let returning = tv == nil || (visit != nil && visit?.target != tv?.key)
        if returning != restoring { restoring = returning; changed(); return }
        if let w = managed, w.value(kAXRoleAttribute) == nil {
            managed = nil
            if visit != nil { positioned = true }
        }
        if managed == nil && (!returning || visit == nil) {
            managed = c.preferred
        }
        if returning && visit == nil {
            if let w = managed {
                if enteredFullscreen { w.setFlag("AXFullScreen", true) }
                if wasMinimized { w.setFlag(kAXMinimizedAttribute, true) }
            }
            forget()
            return
        }
        if !returning && visit == nil {
            guard let tv, let w = managed, let rect = w.rect else { message = "等待 ChatGPT 主窗口"; return }
            if w.minimized {
                if !wasMinimized { wasMinimized = w.setFlag(kAXMinimizedAttribute, false); hold(0.8) }
                message = "等待窗口展开"
                return
            }
            if w.fullscreen {
                if !enteredFullscreen { enteredFullscreen = w.setFlag("AXFullScreen", false); hold(1.25) }
                message = "等待退出系统全屏"
                return
            }
            let home = Home(window: rect, desks: desks, tv: tv, fullscreen: enteredFullscreen, minimized: wasMinimized)
            let percent: Int?
            switch reader.read() {
            case .value(let value): percent = value
            case .busy: hold(0.3); return
            case .ambiguous, .unavailable: percent = nil
            }
            visit = Visit(session: c.session, home: home, originalPercent: percent, target: tv.key)
            save()
        }
        guard let state = visit else { return }
        if !returning && !positioned {
            guard let w = managed, !w.minimized else { message = "等待 ChatGPT 主窗口"; return }
            if !raised {
                c.raise(w)
                raised = true
            }
        }
        var onTV: Bool?
        if positioned && !returning && amount != 0 {
            let focus = c.front ? c.window : managed
            if let focused = focus, focused.isStandard, let rect = focused.rect {
                onTV = Monitor.onTarget(rect, screens: desks.map(\.monitor), selection: state.target)
            }
        }
        guard let desired = PresentationPlan.goal(original: state.originalPercent, television: amount,
                                                   returning: returning, positioned: positioned, focusedOnTV: onTV) else {
            settle.reset()
            message = "等待 ChatGPT 窗口定位"
            return
        }
        if returning && !positioned && !placeWindow(state, desks: desks, tv: tv, returning: true) { return }
        if state.originalPercent != nil, desired != 0, verifiedGoal != desired {
            if positioned && !returning && !settle.ready(desired, at: clock) { return }
            let value: Int
            switch reader.read() {
            case .value(let percent): value = percent
            case .busy: hold(0.28); return
            case .ambiguous: message = "有多个缩放值，已暂停调字"; hold(1); return
            case .unavailable: message = "读不到字号，已暂停调字"; hold(1); return
            }
            if !positioned && !returning && value != desired, let tv, let w = managed {
                guard let frame = w.rect else { message = "等待窗口位置"; return }
                if let safe = PresentationPlan.stagingFrame(for: frame, tv: tv, desks: desks) {
                    guard stagingAttempts < 2 else {
                        message = "请把 ChatGPT 窗口拖回电脑再继续"
                        return
                    }
                    stagingAttempts += 1
                    w.place(safe)
                    hold(0.35)
                    return
                }
            }
            let wasAdjusting = zoom.isPending
            switch zoom.evaluate(value: value, target: desired, time: clock) {
            case .waiting:
                message = "正在核对 \(value)% → \(desired)%"
                return
            case .ready:
                verifiedGoal = desired
                zoom = ZoomPlan()
                defaults.set(value, forKey: "verifiedPercent")
                if wasAdjusting && !returning && !positioned {
                    // Let the final text layout paint on the Mac before moving the window.
                    message = "字号已就绪 · 等待显示"
                    hold(0.18)
                    return
                }
            case .stopped:
                message = "停在 \(value)% · 点重新调整再试"
                hold(1.0)
                return
            case .send(let direction, let retry):
                guard let w = c.window ?? c.preferred, w.isStandard else {
                    message = "等待 ChatGPT 窗口可操作"
                    return
                }
                if retry && !c.front {
                    message = "等待 ChatGPT 回到前台以核对字号"
                    hold(0.45)
                    return
                }
                let method = c.apply(direction, to: w, backgroundMenu: true, preferKey: retry)
                switch method {
                case .menu, .shortcut, .unknown:
                    defaults.set(method.rawValue, forKey: "lastMethod")
                    zoom.sent(at: clock)
                    verifiedGoal = nil
                    if direction == .reset {
                        message = "正在一次恢复到 100%"
                    } else if !positioned && !returning {
                        message = "正在电脑上调整至 \(desired)%"
                    } else {
                        message = "正在调整 \(value)% → \(desired)%"
                    }
                    hold(0.22)
                case .disabled:
                    zoom.stop()
                    message = "已到字号边界 · \(value)%"
                case .wait:
                    message = "等待 ChatGPT 窗口可操作"
                    hold(0.5)
                }
                return
            }
        }
        if !returning && !positioned && !placeWindow(state, desks: desks, tv: tv, returning: false) { return }
        if returning {
            if let w = managed {
                if state.home.fullscreen { w.setFlag("AXFullScreen", true) }
                if state.home.minimized { w.setFlag(kAXMinimizedAttribute, true) }
            }
            message = "已恢复 · 等待下次投屏"
            forget()
            return
        }
        if state.originalPercent == nil { message = "只调整窗口 · 未读到唯一字号" }
        else if amount == 0 { message = "只调整窗口 · 保持原字号" }
        else if desired != amount { message = "电脑模式 · \(desired)%" }
        else { message = "电视模式 · \(desired)% 已核对" }
    }

    private func placeWindow(_ state: Visit, desks: [Desk], tv: Desk?, returning: Bool) -> Bool {
        if let w = managed {
            if w.minimized { message = "等待窗口展开"; return false }
            let desired = returning ? state.home.destination(desks) : tv?.usable
            guard let box = desired, let current = w.rect else { message = "等待窗口位置"; return false }
            if pendingTarget == nil || !pendingTarget!.close(to: box) {
                pendingTarget = box
                attempts = 0
            }
            if !current.close(to: box) && attempts < 2 {
                attempts += 1
                w.place(box)
                message = returning ? "正在恢复原窗口" : "正在移到电视并最大化"
                hold(0.48)
                return false
            }
            if !returning && Desk.largest(current, in: desks)?.number != tv?.number {
                message = "未移到电视，请点「重新调整并铺满电视」"
                return false
            }
            let exact = current.close(to: box)
            defaults.set(exact ? "exact" : "constrained", forKey: "geometryResult")
            pendingTarget = nil
            positioned = true
        }
        return true
    }
}
