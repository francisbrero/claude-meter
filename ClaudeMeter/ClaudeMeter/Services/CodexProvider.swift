import Foundation

struct CodexUsage: Decodable {
    let rateLimit: RateLimit
    let codeReviewRateLimit: RateLimit?

    struct RateLimit: Decodable {
        let primaryWindow, secondaryWindow: Window?
    }

    struct Window: Decodable {
        let usedPercent: Double
        let resetAt: TimeInterval?
    }

    var limits: [UsageLimit] {
        let windows: [(UsageLimit.Kind, Window?)] = [
            (.session, rateLimit.primaryWindow), (.weekly, rateLimit.secondaryWindow),
            (.review, codeReviewRateLimit?.primaryWindow)
        ]
        return windows.compactMap { kind, window in
            guard let window else { return nil }
            return UsageLimit(name: kind, utilization: window.usedPercent,
                              resetTime: window.resetAt.map(Date.init(timeIntervalSince1970:)))
        }
    }
}
