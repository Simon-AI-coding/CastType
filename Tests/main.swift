import Foundation
import CoreGraphics

func testMonitors() {
    let area = CGRect(x: 0, y: 0, width: 100, height: 100)
    let main = Monitor(name: "Retina", frame: area, external: false)
    let left = Monitor(name: "BenQ", frame: area.offsetBy(dx: -100, dy: 0), external: true)
    let tv = Monitor(name: "  映湾投屏 (MiTV-Demo) (AirPlay)  ",
                     frame: area.offsetBy(dx: 100, dy: -10), external: true)
    let second = Monitor(name: "CastBay (Office) (AIRPLAY)",
                         frame: area.offsetBy(dx: 0, dy: 100), external: true)
    let screens = [main, left, tv, second]
    let reconnected = Monitor(name: "映湾投屏 (MiTV-Demo)", frame: tv.frame, external: true)
    precondition(tv.key == "映湾投屏 (mitv-demo)" && tv.key == reconnected.key)
    precondition(tv.matches("") && second.matches("") && second.key == "castbay (office)")
    precondition(!left.matches("") && left.matches("benq") && !tv.matches(second.key))
    let internalTV = Monitor(name: "CastBay", frame: area, external: false)
    precondition(!internalTV.matches("") && !internalTV.matches(internalTV.key))

    func target(_ rect: CGRect, _ selection: String = "") -> Bool? {
        Monitor.onTarget(rect, screens: screens, selection: selection)
    }
    precondition(target(tv.frame) == true && target(second.frame) == true)
    precondition(target(tv.frame, second.key) == false && target(second.frame, tv.key) == false)
    precondition(target(main.frame) == false && target(left.frame) == false)
    precondition(target(left.frame, left.key) == true && target(tv.frame, "missing") == false)
    precondition(target(.zero) == nil && target(.infinite) == nil && target(.null) == nil)
    precondition(target(area.offsetBy(dx: 800, dy: 0)) == nil)
    precondition(Monitor.onTarget(tv.frame, screens: [], selection: "") == nil)
    precondition(Monitor.onTarget(tv.frame, screens: [main, left], selection: "") == false)
    precondition(Monitor.onTarget(tv.frame, screens: [main, reconnected], selection: tv.key) == true)

    // A 100-point window straddles the boundary at x=100. Small ties must hold.
    for x in 0...100 {
        let rect = CGRect(x: x, y: 5, width: 100, height: 50)
        let expected: Bool? = (48...52).contains(x) ? nil : x > 52
        precondition(target(rect) == expected)
        precondition(Monitor.onTarget(rect, screens: screens.reversed(), selection: "") == expected)
    }
    precondition(target(CGRect(x: 10, y: 65, width: 20, height: 80)) == true)
    precondition(target(CGRect(x: 10, y: 60, width: 20, height: 80)) == nil)
    precondition(target(CGRect(x: 195, y: -30, width: 80, height: 40)) == true)
}

func testShortcuts() {
    for key in ["+", "=", "-", "−", "0", "A", "", " ", "–", "++"] {
        for mask in 0...15 {
            let result = Shortcut(character: key, modifiers: mask).direction
            if ["+", "="].contains(key) && mask <= 1 {
                precondition(result == .increase)
            } else if ["-", "−"].contains(key) && mask == 0 {
                precondition(result == .decrease)
            } else if key == "0" && mask == 0 {
                precondition(result == .reset)
            } else {
                precondition(result == nil)
            }
        }
    }
}

func testSettle() {
    var timer = Settle()
    precondition(!timer.ready(4, at: 0))
    precondition(!timer.ready(4, at: 0.41))
    precondition(timer.ready(4, at: 0.42))
    precondition(!timer.ready(0, at: 0.5))
    precondition(!timer.ready(4, at: 0.8))
    precondition(!timer.ready(4, at: 1.1))
    timer.reset()
    precondition(!timer.ready(4, at: 10))
    precondition(timer.ready(4, at: 11))
    precondition(!timer.ready(0, at: 12, delay: 1))
    precondition(timer.ready(0, at: 13, delay: 1))
}

func testZoom() {
    var p = ZoomPlan()
    precondition(p.evaluate(value: 110, target: 160, time: 0) == .send(.increase, retry: false))
    p.sent(at: 0)
    precondition(p.evaluate(value: 110, target: 160, time: 2.39) == .waiting)
    precondition(p.evaluate(value: 110, target: 160, time: 2.41) == .send(.increase, retry: true))
    p.sent(at: 2.41)
    precondition(p.evaluate(value: 110, target: 160, time: 5) == .stopped)
    precondition(p.evaluate(value: 110, target: 160, time: 50) == .stopped)
    precondition(p.evaluate(value: 110, target: 110, time: 51) == .ready)
    precondition(p.evaluate(value: 180, target: 160, time: 52) == .send(.decrease, retry: false))
    p.sent(at: 52)
    precondition(p.evaluate(value: 170, target: 160, time: 53) == .waiting)
    precondition(p.evaluate(value: 170, target: 160, time: 54) == .send(.decrease, retry: false))
    p.sent(at: 54)
    precondition(p.evaluate(value: 160, target: 160, time: 55) == .ready)
    precondition(p.evaluate(value: 160, target: 110, time: 56) == .send(.decrease, retry: false))
    p.sent(at: 56)
    precondition(p.evaluate(value: 90, target: 110, time: 57) == .stopped)
    for value in [80, 99, 101, 160, 200] {
        var reset = ZoomPlan()
        precondition(reset.evaluate(value: value, target: 100, time: 0) == .send(.reset, retry: false))
        reset.sent(at: 0)
        precondition(reset.evaluate(value: value, target: 100, time: 2.39) == .waiting)
        precondition(reset.evaluate(value: value, target: 100, time: 2.41) == .send(.reset, retry: true))
        reset.sent(at: 2.41)
        precondition(reset.evaluate(value: value, target: 100, time: 5) == .stopped)
        precondition(reset.evaluate(value: 100, target: 100, time: 6) == .ready)
    }
}

func testPresentation() {
    let focusStates: [Bool?] = [true, false, nil]
    for focus in focusStates {
        for positioned in [true, false] {
            for returning in [true, false] {
                for television in [0, 100, 160] {
                    func goal(_ original: Int?) -> Int? {
                        PresentationPlan.goal(original: original, television: television, returning: returning,
                                              positioned: positioned, focusedOnTV: focus)
                    }
                    precondition(goal(nil) == 0)
                    if returning || television == 0 {
                        precondition(goal(130) == 130)
                    } else if !positioned {
                        precondition(goal(130) == television)
                    } else {
                        precondition(goal(130) == focus.map { $0 ? television : 130 })
                    }
                }
            }
        }
    }

    var seed: UInt64 = 88
    for cycle in 0..<100 {
        var plan = ZoomPlan()
        seed = seed &* 6364136223846793005 &+ 1
        let original = cycle % 4 == 0 ? 100 : 80 + Int((seed >> 32) % 12) * 10
        let television = 140 + Int((seed >> 24) % 6) * 10
        var current = original
        var positioned = false
        var resets = 0
        for t in 0..<200 {
            // Start on the Mac. Only move the window once its TV size is confirmed.
            let focus: Bool? = (40..<50).contains(t) ? nil : positioned && !(50..<100).contains(t)
            let goal = PresentationPlan.goal(original: original, television: television, returning: t >= 150,
                                             positioned: positioned, focusedOnTV: focus)
            if (40..<50).contains(t) {
                precondition(positioned && goal == nil && current == television)
                continue
            }
            guard let target = goal else { fatalError("Unexpected missing zoom goal") }
            precondition(target == ((50..<100).contains(t) || t >= 150 ? original : television))
            let time = Double(t)
            switch plan.evaluate(value: current, target: target, time: time) {
            case .send(let direction, _):
                plan.sent(at: time)
                precondition(plan.evaluate(value: current, target: target, time: time + 0.01) == .waiting)
                if target == 100 {
                    precondition(direction == .reset)
                    current = 100
                    resets += 1
                } else {
                    precondition(direction == (current < target ? .increase : .decrease))
                    current += current < target ? 10 : -10
                }
            case .ready:
                precondition(current == target)
                if !positioned {
                    precondition(current == television)
                    positioned = true
                }
            case .waiting: break
            case .stopped: fatalError("Unexpected stalled state")
            }
            if [39, 99, 149, 199].contains(t) { precondition(current == target) }
        }
        precondition(current == original && resets == (original == 100 ? 2 : 0))
    }
}

func testLayout() throws {
    func desk(_ name: String, _ id: UInt32, _ frame: CGRect, _ usable: CGRect) -> Desk {
        Desk(monitor: Monitor(name: name, frame: frame, external: id != 1), usable: usable, number: id)
    }
    let main = desk("Retina", 1, CGRect(x: 0, y: 0, width: 1470, height: 956),
                    CGRect(x: 0, y: 32, width: 1470, height: 864))
    let left = desk("BenQ", 2, CGRect(x: -1920, y: -72, width: 1920, height: 1080),
                    CGRect(x: -1920, y: -48, width: 1920, height: 1056))
    let tv = desk("映湾投屏 (AirPlay)", 12, CGRect(x: 1470, y: -124, width: 1920, height: 1080),
                  CGRect(x: 1470, y: -100, width: 1920, height: 1056))
    let all = [main, left, tv]
    let rect = CGRect(x: -1720, y: 28, width: 900, height: 600)
    // A pre-positioned TV window must be off the TV before any intermediate zoom command.
    precondition(PresentationPlan.stagingFrame(for: rect, tv: tv, desks: all) == nil)
    let staged = PresentationPlan.stagingFrame(for: tv.usable, tv: tv, desks: all)
    precondition(staged == main.usable)
    let crossing = CGRect(x: 1400, y: 120, width: 900, height: 600)
    let stagedCrossing = PresentationPlan.stagingFrame(for: crossing, tv: tv, desks: all)!
    precondition(main.usable.contains(stagedCrossing) && !tv.monitor.frame.intersects(stagedCrossing))
    precondition(PresentationPlan.stagingFrame(for: tv.usable, tv: tv, desks: [tv]) == nil)
    let home = Home(window: rect, desks: all, tv: tv, minimized: true)
    precondition(home.name == left.key && home.number == left.number && !home.startedOnTV)
    precondition(home.original == rect && home.originalScreen == left.monitor.frame)
    precondition(home.relative == CGRect(x: 200, y: 100, width: 900, height: 600))
    precondition(home.destination([]) == nil)
    let data = try JSONEncoder().encode(home)
    let restored = try JSONDecoder().decode(Home.self, from: data)
    precondition(restored.minimized && !restored.fullscreen && !restored.startedOnTV)
    precondition(restored.destination([main, left]) == rect)

    // After a reconnect prefer the exact screen over any same-name display.
    let twin = desk("BenQ", 42, tv.monitor.frame, tv.usable)
    precondition(home.destination([main, twin, left]) == rect)
    let newPrimary = desk("BenQ", 9, CGRect(x: 0, y: 0, width: 1920, height: 1080),
                          CGRect(x: 0, y: 24, width: 1920, height: 1056))
    precondition(home.destination([newPrimary]) == home.relative)
    let above = desk("BenQ", 2, CGRect(x: 100, y: -1080, width: 1920, height: 1080),
                     CGRect(x: 100, y: -1056, width: 1920, height: 1056))
    precondition(home.destination([main, above]) == rect.offsetBy(dx: 2020, dy: -1008))
    precondition(home.destination([main]) == CGRect(x: 285, y: 164, width: 900, height: 600))

    // A fully expanded TV window must fit below the laptop menu and above its Dock.
    let onTV = Home(window: tv.usable, desks: all, tv: tv, fullscreen: true)
    precondition(onTV.startedOnTV && onTV.fullscreen && !onTV.minimized)
    precondition(onTV.destination(all) == tv.usable)
    precondition(onTV.destination([main, left]) == main.usable)
    let smaller = desk("BenQ", 2, CGRect(x: -800, y: 0, width: 800, height: 600),
                       CGRect(x: -800, y: 24, width: 800, height: 540))
    precondition(home.destination([main, smaller]) == smaller.usable)

    // Preserve straddling positions and fractional coordinates when nothing moved.
    let spanning = CGRect(x: -610.5, y: 30.5, width: 830, height: 500)
    precondition(Desk.largest(spanning, in: all)?.number == left.number)
    precondition(Home(window: spanning, desks: all, tv: tv).destination([main, left]) == spanning)
    precondition(Desk.largest(rect.offsetBy(dx: -4000, dy: 0), in: all) == nil)
    precondition(rect.close(to: rect.offsetBy(dx: 3, dy: -3)))
    precondition(!rect.close(to: rect.offsetBy(dx: 4, dy: 0)))
    precondition(!rect.close(to: rect.insetBy(dx: 0, dy: 2)))
}

testMonitors()
testShortcuts()
testSettle()
testZoom()
testPresentation()
try testLayout()
print("PASS: display matching, geometry, shortcuts, settling, reset, 20,000 presentation events and layout restoration")
