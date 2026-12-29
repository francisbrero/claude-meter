import UserNotifications
import XCTest

final class LimitTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func limit(_ kind: UsageLimit.Kind, _ value: Double, end: TimeInterval? = 3600) -> UsageLimit {
        UsageLimit(name: kind, utilization: value, resetTime: end.map(now.addingTimeInterval))
    }

    func testAutoSelectsPerProviderAndKeepsManualModes() {
        let claude = UsageData(limits: [limit(.session, 92), limit(.weekly, 34)])
        let codex = UsageData(limits: [limit(.session, 12), limit(.weekly, 78)])
        XCTAssertEqual(claude.featured(for: .auto)?.name, .session)
        XCTAssertEqual(codex.featured(for: .auto)?.name, .weekly)
        XCTAssertEqual(claude.featured(for: .weekly)?.displayValue, "34%")
        XCTAssertEqual(codex.featured(for: .session)?.displayValue, "12%")
    }

    func testAutoHandlesTiesAdditionalLimitsAndUncappedSpending() {
        var spend = limit(.monthly, 100)
        spend.isUnlimited = true
        spend.creditsUsed = 120_000
        let tie = [limit(.session, 82), limit(.weekly, 82)]
        XCTAssertEqual(UsageData(limits: tie + [spend]).featured(for: .auto)?.name, .session)
        for kind in [UsageLimit.Kind.review, .monthly, .opus] {
            XCTAssertEqual(UsageData(limits: tie + [limit(kind, 83)]).featured(for: .auto)?.name, kind)
        }
        XCTAssertEqual(UsageData(limits: [spend]).featured(for: .auto)?.displayValue, "$1.2k")
        XCTAssertNil(UsageData(limits: []).featured(for: .auto))
    }

    func testHighWeeklyUsageDoesNotSilenceSessionOrOtherLimits() {
        var alerts = NotificationManager()
        func warning(_ kind: UsageLimit.Kind, _ percent: Double, _ provider: Provider = .claude) -> UNNotificationRequest? {
            alerts.alert(for: limit(kind, percent), provider: provider, at: now)
        }
        XCTAssertNotNil(warning(.weekly, 95))
        XCTAssertNil(warning(.session, 79.9))
        XCTAssertNotNil(warning(.session, 80))
        XCTAssertNil(warning(.session, 87))
        let alert = warning(.session, 92)
        XCTAssertEqual(alert?.content.title, "Claude · 5-hour limit")
        XCTAssertTrue(alert?.content.body.contains("92% used") == true)
        XCTAssertTrue(alert?.content.body.contains("Resets in") == true)
        XCTAssertNil(warning(.session, 94))
        XCTAssertNotNil(warning(.session, 91, .codex))
        XCTAssertNotNil(warning(.opus, 89))
        XCTAssertNil(warning(.weekly, 96))
    }

    func testConfirmedResetOnlyOnceAfterExhaustionAndRearmsTheWindow() {
        var alerts = NotificationManager()
        alerts.seed(UsageData(limits: [limit(.weekly, 97), limit(.session, 100)]), for: .codex)
        let next = now.addingTimeInterval(3601)
        XCTAssertNil(alerts.alert(for: limit(.session, 100), provider: .codex, at: next))
        let fresh = limit(.session, 4, end: 21600)
        let reset = alerts.alert(for: fresh, provider: .codex, at: next)
        XCTAssertEqual(reset?.content.title.hasSuffix(" reset"), true)
        XCTAssertTrue(reset?.content.body.contains("4% used") == true)
        XCTAssertNil(alerts.alert(for: fresh, provider: .codex, at: next))
        XCTAssertNotNil(alerts.alert(for: limit(.session, 83, end: 21600), provider: .codex, at: next))
        XCTAssertNil(alerts.alert(for: limit(.weekly, 1, end: 604800), provider: .codex, at: next))
    }

    func testBurstSendsOneWarningAndKeepsProvidersSeparate() {
        var requests: [UNNotificationRequest] = []
        var alerts = NotificationManager { requests.append($0) }
        let usage = UsageData(limits: [limit(.session, 96), limit(.weekly, 88)], date: now)
        alerts.seed(usage, for: .codex)
        alerts.seed(UsageData(limits: [limit(.session, 30)]), for: .claude)
        for _ in 0..<3 {
            for provider in Provider.allCases {
                alerts.check(usage, for: provider, notifyOnReset: true)
            }
        }
        XCTAssertEqual(requests.map(\.content.title), ["Claude · 5-hour limit", "Claude · Weekly limit"])
        XCTAssertNotEqual(requests.first?.identifier, requests.last?.identifier)
        let higher = UsageData(limits: [limit(.weekly, 90)], date: now)
        alerts.check(higher, for: .claude, notifyOnReset: false)
        alerts.check(higher, for: .codex, notifyOnReset: false)
        XCTAssertEqual(requests.count, 4)
        XCTAssertEqual(requests[1].identifier, requests[2].identifier)
        XCTAssertNotEqual(requests[2].identifier, requests[3].identifier)
    }

    func testCustomWarningsHandleBurstsAndDoNotReplayMutedCrossings() {
        var requests: [UNNotificationRequest] = []
        var alerts = NotificationManager { requests.append($0) }
        func read(_ value: Double, warnings: Set<Int>) {
            alerts.check(UsageData(limits: [limit(.weekly, value)], date: now), for: .codex,
                         notifyOnReset: false, thresholds: warnings)
        }
        read(49.9, warnings: [50])
        read(89, warnings: [50, 70])
        read(90, warnings: [95, 100])
        read(96, warnings: [])
        read(97, warnings: [95, 100])
        read(100, warnings: [100])
        read(100, warnings: [100])
        XCTAssertEqual(requests.map { $0.content.body.prefix { $0 != " " } }, ["89%", "100%"])
    }

    func testRecoveryIsIndependentOfWarningsWithoutAResetDate() {
        for warnings: Set<Int> in [[], [50, 70], [100]] {
            var alerts = NotificationManager()
            func read(_ value: Double) -> String? {
                alerts.alert(for: limit(.session, value, end: nil), provider: .claude,
                             at: now, thresholds: warnings)?.content.title
            }
            XCTAssertEqual(read(50), warnings.contains(50) ? "Claude · 5-hour limit" : nil)
            XCTAssertNil(read(10))
            XCTAssertEqual(read(51), warnings.contains(50) ? "Claude · 5-hour limit" : nil)
            _ = read(100)
            XCTAssertNil(read(99))
            XCTAssertEqual(read(60), "Claude · 5-hour limit reset")
            XCTAssertNil(read(60))
        }
    }

    func testExpiredReadingsAreIgnoredUntilFreshUsageArrives() {
        var alerts = NotificationManager()
        alerts.seed(UsageData(limits: [limit(.session, 100)]), for: .claude)
        let next = now.addingTimeInterval(3601)
        XCTAssertNil(alerts.alert(for: limit(.session, 1), provider: .claude, at: next))
        XCTAssertNil(alerts.alert(for: limit(.weekly, 95), provider: .claude, at: next))
        let fresh = limit(.session, 3, end: nil)
        let request = alerts.alert(for: fresh, provider: .claude, at: next)
        XCTAssertEqual(request?.content.title, "Claude · 5-hour limit reset")
        XCTAssertNil(alerts.alert(for: fresh, provider: .claude, at: next))
    }

    func testResetTimeDriftAndSameWindowCorrectionsAreQuiet() {
        var alerts = NotificationManager()
        alerts.seed(UsageData(limits: [limit(.weekly, 100)]), for: .claude)
        for value in [99.0, 79, 80, 90, 100] {
            XCTAssertNil(alerts.alert(for: limit(.weekly, value, end: 3605), provider: .claude, at: now))
        }
        XCTAssertNil(alerts.alert(for: limit(.weekly, 99, end: 3720), provider: .claude, at: now))
        XCTAssertNil(alerts.alert(for: limit(.weekly, 100, end: nil), provider: .claude, at: now))
        XCTAssertNil(alerts.alert(for: limit(.weekly, 78, end: nil), provider: .claude, at: now))
    }

    func testNoResetDateAndUnlimitedPlan() {
        var alerts = NotificationManager()
        var monthly = limit(.monthly, 100, end: nil)
        monthly.isUnlimited = true
        XCTAssertNil(alerts.alert(for: monthly, provider: .claude, at: now))
        monthly.isUnlimited = false
        XCTAssertNotNil(alerts.alert(for: monthly, provider: .claude, at: now))
        let fresh = limit(.monthly, 1, end: nil)
        XCTAssertEqual(alerts.alert(for: fresh, provider: .claude, at: now)?.content.title.hasSuffix(" reset"), true)
        XCTAssertNil(alerts.alert(for: fresh, provider: .claude, at: now))
    }
}
