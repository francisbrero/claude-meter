import Foundation

struct ProviderState {
    typealias Sample = (date: Date, percent: Double)
    private static let window: TimeInterval = 30 * 60

    private(set) var usage: UsageData?
    var error: String?
    private(set) var samples: [UsageLimit.Kind: [Sample]] = [:]

    mutating func record(_ latest: UsageData) {
        let previous = usage
        usage = latest
        error = nil
        guard let previous, previous.date < latest.date,
              latest.date.timeIntervalSince(previous.date) <= Self.window else {
            samples.removeAll()
            return
        }

        // Keep only continuous runs of comparable readings, separately for each limit.
        var next: [UsageLimit.Kind: [Sample]] = [:]
        for limit in latest.limits where limit.hasCap {
            guard let old = previous.limits.first(where: { $0.name == limit.name }),
                  old.hasCap, old.monthlyLimit == limit.monthlyLimit,
                  old.utilization <= limit.utilization else { continue }
            let end = limit.resetTime ?? .distantFuture
            let oldEnd = old.resetTime ?? .distantFuture
            // Tolerate small corrections to a countdown, never an elapsed window.
            guard min(end, oldEnd) > latest.date, abs(end.timeIntervalSince(oldEnd)) < 60 else { continue }

            var history = samples[limit.name] ?? []
            history.removeAll { latest.date.timeIntervalSince($0.date) > Self.window }
            // Frequent manual refreshes still cost at most one sample per minute.
            if previous.date.timeIntervalSince(history.last?.date ?? .distantPast) >= 60 {
                history.append((previous.date, old.utilization))
            }
            next[limit.name] = history
        }
        samples = next
    }

    func change(for limit: UsageLimit, at now: Date) -> UsageChange? {
        guard error == nil, let date = usage?.date, now.timeIntervalSince(date) < Self.window,
              (limit.resetTime ?? .distantFuture) > now,
              let baseline = samples[limit.name]?.first else { return nil }
        let points = min(limit.utilization, 100) - max(baseline.percent, 0)
        guard points > 0 else { return nil }
        return UsageChange(points: points, elapsed: date.timeIntervalSince(baseline.date))
    }
}

struct UsageChange {
    let points: Double
    let elapsed: TimeInterval

    var label: String {
        let rounded = (points * 10).rounded() / 10
        let amount = rounded == 0 ? "<\(0.1.formatted())" : "+\(rounded.formatted())"
        let unit = rounded == 1 ? "percentage point" : "percentage points"
        let duration = elapsed < 60 ? "<1m" : "\(Int((elapsed / 60).rounded()))m"
        return "\(amount) \(unit) over \(duration)"
    }
}
