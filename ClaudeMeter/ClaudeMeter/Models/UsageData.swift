import AppKit

enum DisplayMode: String {
    case session, weekly, auto
}

struct UsageData: Codable {
    let limits: [UsageLimit]
    var date = Date()

    func featured(for mode: DisplayMode) -> UsageLimit? {
        if mode != .auto {
            let preferred: UsageLimit.Kind = mode == .session ? .session : .weekly
            if let match = limits.first(where: { $0.name == preferred }) { return match }
            if let monthly = limits.first(where: { $0.name == .monthly }) { return monthly }
        }
        // Equal percentages keep the provider's original order.
        return limits.lazy.filter(\.hasCap).max { $0.utilization < $1.utilization } ?? limits.first
    }
}

extension Date {
    private static let countdown: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        return formatter
    }()

    func resetLabel(at now: Date) -> String {
        let remaining = timeIntervalSince(now)
        if remaining <= 0 { return "Resets now" }
        if remaining < 60 { return "Resets in <1m" }
        guard let duration = Self.countdown.string(from: remaining) else { return "Resets \(formatted())" }
        return "Resets in \(duration)"
    }

    func age(at now: Date) -> String {
        let elapsed = now.timeIntervalSince(self)
        if elapsed < 60 { return "Updated just now" }
        guard let age = Self.countdown.string(from: elapsed) else { return "Updated \(formatted())" }
        return "Updated \(age) ago"
    }
}

struct UsageLimit: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case session = "5 Hour"
        case weekly = "Weekly"
        case opus = "Opus"
        case sonnet = "Sonnet"
        case cowork = "Cowork"
        case review = "Code Review"
        case monthly = "Monthly"

        var title: String {
            switch self {
            case .session: return "5 hours"
            case .review: return "Code review"
            default: return rawValue
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            // Older caches included dollar amounts in the monthly limit name.
            let name = value.hasPrefix("Monthly (") ? Kind.monthly.rawValue : value
            guard let kind = Kind(rawValue: name) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown limit")
            }
            self = kind
        }
    }

    let name: Kind
    let utilization: Double
    let resetTime: Date?
    var isUnlimited: Bool?
    var creditsUsed: Double?
    var monthlyLimit: Double?

    var id: Kind { name }
    var hasCap: Bool { isUnlimited != true }
    var title: String { hasCap ? name.title : "Monthly spend" }
    var fraction: Double { min(max(utilization / 100, 0), 1) }

    var color: NSColor {
        if !hasCap, let cents = creditsUsed {
            switch cents {
            case ..<20_000: return .systemGreen
            case ..<100_000: return .systemOrange
            case ..<200_000: return .systemRed
            default: return .labelColor
            }
        }
        switch utilization {
        case ..<70: return .systemGreen
        case ..<90: return .systemOrange
        default: return .systemRed
        }
    }

    var displayValue: String {
        if !hasCap { return creditsUsed.map(Self.dollars) ?? "—" }
        return "\(Int(min(max(utilization, 0), 100)))%"
    }

    var spending: String? {
        guard hasCap, let used = creditsUsed, let cap = monthlyLimit else { return nil }
        return "\(Self.dollars(used)) of \(Self.dollars(cap))"
    }

    private static func dollars(_ cents: Double) -> String {
        cents >= 100_000 ? String(format: "$%.1fk", cents / 100_000) : String(format: "$%.0f", cents / 100)
    }
}
