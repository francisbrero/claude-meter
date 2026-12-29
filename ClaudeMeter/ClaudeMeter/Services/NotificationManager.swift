import UserNotifications

struct NotificationManager {
    static let defaultWarnings: Set<Int> = [80, 90]
    private var peaks: [String: (percent: Double, end: Date?)] = [:]
    private let deliver: (UNNotificationRequest) -> Void

    init(deliver: @escaping (UNNotificationRequest) -> Void = { UNUserNotificationCenter.current().add($0) }) {
        self.deliver = deliver
    }

    // A cached reading is a baseline only. It never generates a notification.
    mutating func seed(_ usage: UsageData?, for provider: Provider) {
        let prefix = provider.rawValue + "."
        peaks = peaks.filter { !$0.key.hasPrefix(prefix) }
        for limit in usage?.limits ?? [] where limit.hasCap {
            peaks[prefix + limit.name.rawValue] = (limit.utilization, limit.resetTime)
        }
    }

    mutating func check(_ usage: UsageData, for provider: Provider, notifyOnReset: Bool,
                        thresholds: Set<Int> = defaultWarnings) {
        for limit in usage.limits {
            if let request = alert(for: limit, provider: provider, at: usage.date,
                                   notifyOnReset: notifyOnReset, thresholds: thresholds) {
                deliver(request)
            }
        }
    }

    mutating func alert(for limit: UsageLimit, provider: Provider, at now: Date,
                        notifyOnReset: Bool = true, thresholds: Set<Int> = defaultWarnings) -> UNNotificationRequest? {
        let id = provider.rawValue + "." + limit.name.rawValue
        guard limit.hasCap else {
            peaks[id] = nil
            return nil
        }

        // Providers can briefly return the expired window while they roll it over.
        if let end = limit.resetTime, end <= now { return nil }
        let previous = peaks[id] ?? (percent: 0, end: nil)
        let newWindow: Bool
        if let end = previous.end {
            // A revised countdown alone doesn't mean the allowance refreshed.
            newWindow = now >= end && (limit.resetTime != nil || limit.utilization < previous.percent)
        } else {
            // Without a reset date, wait for a drop below the earliest warning.
            // Full-limit recovery stays independent of the warning preferences.
            let boundary = previous.percent >= 100 ? 80 : Double(min(thresholds.min() ?? 80, 80))
            newWindow = previous.percent >= boundary && limit.utilization < boundary
        }
        let peak = newWindow ? 0 : previous.percent
        let end = limit.resetTime ?? (newWindow ? nil : previous.end)
        peaks[id] = (max(peak, limit.utilization), end)

        let reset = newWindow && previous.percent >= 100 && limit.utilization < 100 && notifyOnReset
        let crossed = thresholds.contains { peak < Double($0) && limit.utilization >= Double($0) }
        guard reset || crossed else { return nil }

        let name = limit.name == .session ? "5-hour" : limit.title
        let content = UNMutableNotificationContent()
        content.title = "\(provider.name) · \(name) limit" + (reset ? " reset" : "")
        content.body = "\(limit.displayValue) used"
        if reset {
            content.body += " in the new window."
        } else if let end = limit.resetTime {
            content.body += " · " + end.resetLabel(at: now)
        }
        content.sound = .default
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }
}
