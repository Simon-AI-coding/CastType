import Foundation
import CoreGraphics

struct Desk {
    let monitor: Monitor
    let usable: CGRect
    let number: UInt32
    var key: String { monitor.key }

    static func largest(_ window: CGRect, in list: [Desk]) -> Desk? {
        func area(_ desk: Desk) -> CGFloat {
            let r = desk.monitor.frame.intersection(window)
            return r.isEmpty ? 0 : r.width * r.height
        }
        return list.max { area($0) < area($1) }.flatMap { area($0) > 0 ? $0 : nil }
    }
}

struct Home: Codable {
    let name: String
    let number: UInt32
    let relative: CGRect
    let original: CGRect
    let originalScreen: CGRect
    let startedOnTV: Bool
    let fullscreen: Bool
    let minimized: Bool

    init(window: CGRect, desks: [Desk], tv: Desk, fullscreen: Bool = false, minimized: Bool = false) {
        let source = Desk.largest(window, in: desks) ?? tv
        name = source.key
        number = source.number
        original = window
        originalScreen = source.monitor.frame
        relative = window.offsetBy(dx: -source.monitor.frame.minX, dy: -source.monitor.frame.minY)
        startedOnTV = source.number == tv.number
        self.fullscreen = fullscreen
        self.minimized = minimized
    }

    func destination(_ list: [Desk]) -> CGRect? {
        guard let first = list.first else { return nil }
        let same = list.first { $0.key == name && $0.number == number } ?? list.first { $0.key == name }
        let desk = same ?? first
        let area = desk.usable
        if same != nil && desk.monitor.frame == originalScreen && original.intersects(area) {
            return original
        }
        let w = min(relative.width, area.width), h = min(relative.height, area.height)
        let x = same == nil ? area.midX - w / 2 : desk.monitor.frame.minX + relative.minX
        let y = same == nil ? area.midY - h / 2 : desk.monitor.frame.minY + relative.minY
        return CGRect(x: max(area.minX, min(x, area.maxX - w)), y: max(area.minY, min(y, area.maxY - h)),
                      width: w, height: h).integral
    }
}

extension CGRect {
    func close(to rect: CGRect, tolerance: CGFloat = 3) -> Bool {
        abs(minX - rect.minX) <= tolerance && abs(minY - rect.minY) <= tolerance &&
        abs(width - rect.width) <= tolerance && abs(height - rect.height) <= tolerance
    }
}

enum PresentationPlan {
    // Until the first placement, the window intentionally remains on the computer.
    static func goal(original: Int?, television: Int, returning: Bool,
                     positioned: Bool, focusedOnTV: Bool?) -> Int? {
        guard let original else { return 0 }
        if returning || television == 0 { return original }
        if !positioned { return television }
        return focusedOnTV.map { $0 ? television : original }
    }

    // Handle a window macOS placed on the TV before we saw the connection.
    static func stagingFrame(for window: CGRect, tv: Desk, desks: [Desk]) -> CGRect? {
        guard window.intersects(tv.monitor.frame) else { return nil }
        let others = desks.filter { $0.number != tv.number && !$0.usable.isEmpty }
        guard let desk = Desk.largest(window, in: others) ?? others.first else { return nil }
        let area = desk.usable
        let size = CGSize(width: min(window.width, area.width), height: min(window.height, area.height))
        return CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                      width: size.width, height: size.height).integral
    }
}
