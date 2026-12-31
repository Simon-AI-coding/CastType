import Foundation

// Use the observed percentage, never the count of accepted AX actions.
struct ZoomPlan {
    enum Decision: Equatable {
        case ready, waiting, stopped
        case send(Direction, retry: Bool)
    }
    private var goal: Int?
    private var last: Int?
    private var sentAt: TimeInterval?
    private var attempts = 0
    private var changes = 0
    private var cooldown: TimeInterval = 0
    private var failed = false
    var isPending: Bool { sentAt != nil }

    mutating func evaluate(value: Int, target: Int, time: TimeInterval) -> Decision {
        if let sentAt, value == last, time - sentAt < 2.4 { return .waiting }
        if goal != target {
            self = ZoomPlan()
            goal = target
        }
        if last != value {
            let old = last
            if sentAt != nil {
                changes += 1
                cooldown = time + 0.15
                if let old, (old < target && value > target) || (old > target && value < target) {
                    failed = true
                }
            }
            attempts = 0
            sentAt = nil
            last = value
        }
        if value == target { return .ready }
        guard attempts < 2, changes < 32, !failed else { return .stopped }
        guard time >= cooldown else { return .waiting }
        if target == 100 { return .send(.reset, retry: attempts > 0) }
        return .send(value < target ? .increase : .decrease, retry: attempts > 0)
    }

    mutating func sent(at time: TimeInterval) {
        attempts += 1
        sentAt = time
    }

    mutating func stop() { failed = true }
}
