import Foundation
import CoreGraphics

struct Monitor {
    let name: String
    let frame: CGRect
    let external: Bool

    // The AirPlay suffix and display IDs can change after reconnecting.
    var key: String {
        name.replacingOccurrences(of: #"\s*\(AirPlay\)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    func matches(_ selection: String) -> Bool {
        guard external else { return false }
        if !selection.isEmpty { return key == selection }
        return key.contains("映湾") || key.contains("castbay")
    }

    static func onTarget(_ window: CGRect, screens: [Monitor], selection: String) -> Bool? {
        guard !screens.isEmpty, !window.isEmpty, !window.isInfinite else { return nil }
        if !screens.contains(where: { $0.matches(selection) }) { return false }
        var target: CGFloat = 0
        var other: CGFloat = 0
        for display in screens {
            let part = window.intersection(display.frame)
            if part.isEmpty { continue }
            let area = part.width * part.height
            if display.matches(selection) { target = max(target, area) }
            else { other = max(other, area) }
        }
        let sum = target + other
        guard sum > 0, abs(target - other) > sum * 0.04 else { return nil }
        return target > other
    }
}

enum Direction: Int, Codable { case increase = 1, decrease = -1, reset = 0 }

struct Shortcut {
    let character: String
    let modifiers: Int
    var direction: Direction? {
        // AX hides Command in the modifier mask. Shift is sometimes present for +.
        switch (character, modifiers) {
        case ("+", 0), ("+", 1), ("=", 0), ("=", 1): return .increase
        case ("0", 0): return .reset
        case ("-", 0), ("−", 0): return .decrease
        default: return nil
        }
    }
}

struct Settle {
    private var since: TimeInterval = 0
    private var pending: Int?
    mutating func reset() { pending = nil }
    mutating func ready(_ value: Int, at time: TimeInterval, delay: TimeInterval = 0.42) -> Bool {
        if pending != value {
            pending = value
            since = time
            return false
        }
        return time - since >= delay
    }
}
