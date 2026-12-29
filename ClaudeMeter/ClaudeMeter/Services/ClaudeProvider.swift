import Foundation

struct ClaudeUsage: Decodable {
    let fiveHour, sevenDay, sevenDayOpus, sevenDaySonnet, sonnetOnly, sevenDayCowork: Window?
    let extraUsage: Extra?

    struct Window: Decodable {
        let utilization: Double?
        let resetsAt: String?
    }

    struct Extra: Decodable {
        let isEnabled: Bool?
        let utilization, usedCredits, monthlyLimit: Double?
        let resetsAt: String?
    }

    func limits(now: Date = Date()) -> [UsageLimit] {
        let windows: [(UsageLimit.Kind, Window?)] = [
            (.session, fiveHour), (.weekly, sevenDay), (.opus, sevenDayOpus),
            (.sonnet, sevenDaySonnet ?? sonnetOnly), (.cowork, sevenDayCowork)
        ]
        var limits = windows.compactMap { kind, window -> UsageLimit? in
            guard let window, let percent = window.utilization else { return nil }
            return UsageLimit(name: kind, utilization: percent, resetTime: reset(window.resetsAt))
        }
        if let extra = extraUsage, extra.isEnabled == true {
            let cap = extra.monthlyLimit ?? 0
            let percent = cap > 0 ? (extra.usedCredits ?? 0) * 100 / cap : 0
            let nextMonth = Calendar.current.dateInterval(of: .month, for: now)?.end
            limits.append(UsageLimit(
                name: .monthly, utilization: extra.utilization ?? percent,
                resetTime: reset(extra.resetsAt) ?? nextMonth,
                isUnlimited: cap <= 0, creditsUsed: extra.usedCredits, monthlyLimit: extra.monthlyLimit
            ))
        }
        return limits
    }

    private func reset(_ value: String?) -> Date? {
        guard let value else { return nil }
        return (try? Date(value, strategy: .iso8601)) ??
            (try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}
