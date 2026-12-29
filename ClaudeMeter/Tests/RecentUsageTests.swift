import XCTest

final class RecentUsageTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func reading(_ seconds: TimeInterval, _ limits: UsageLimit...) -> UsageData {
        UsageData(limits: limits, date: start.addingTimeInterval(seconds))
    }

    private func session(_ value: Double, end: TimeInterval? = nil) -> UsageLimit {
        UsageLimit(name: .session, utilization: value, resetTime: end.map(start.addingTimeInterval))
    }

    func testBurstAndShorterHistoryShowMeasuredTime() throws {
        var state = ProviderState()
        state.record(reading(0, session(74)))
        XCTAssertNil(state.change(for: session(74), at: start))
        state.record(reading(600, session(74)))
        XCTAssertNil(state.change(for: session(74), at: start.addingTimeInterval(600)))
        state.record(reading(720, session(77)))
        let short = try XCTUnwrap(state.change(for: session(77), at: start.addingTimeInterval(721)))
        XCTAssertEqual(short.label, "+3 percentage points over 12m")
        state.record(reading(1800, session(92)))
        let burst = try XCTUnwrap(state.change(for: session(92), at: start.addingTimeInterval(1800)))
        XCTAssertEqual(burst.label, "+18 percentage points over 30m")
        state.record(reading(1801, session(93)))
        XCTAssertEqual(state.change(for: session(93), at: start.addingTimeInterval(1801))?.elapsed, 1201)
    }

    func testEachIntervalAndRapidManualRefreshesStayBounded() throws {
        for interval in [1, 120, 300, 600] {
            var state = ProviderState()
            for second in stride(from: 0, through: 3600, by: interval) {
                let at = Double(second)
                state.record(reading(at, session(at / 60)))
            }
            let change = try XCTUnwrap(state.change(for: session(60), at: start.addingTimeInterval(3600)))
            XCTAssertEqual(change.elapsed, 1800)
            XCTAssertEqual(change.points, 30)
            XCTAssertEqual(state.samples[.session]?.count, 1800 / max(interval, 60))
        }
    }

    func testResetCannotInflateUsageOrClearAnotherLimit() {
        func week(_ value: Double) -> UsageLimit {
            UsageLimit(name: .weekly, utilization: value, resetTime: nil)
        }
        var state = ProviderState(usage: reading(0, session(20, end: 100), week(30)))
        state.record(reading(80, week(32), session(25, end: 102)))
        XCTAssertEqual(state.change(for: session(25, end: 102), at: start.addingTimeInterval(80))?.points, 5)
        XCTAssertNil(state.change(for: session(25, end: 102), at: start.addingTimeInterval(102)))
        state.record(reading(120, session(28, end: 18100), week(33)))
        let now = start.addingTimeInterval(120)
        XCTAssertNil(state.change(for: session(28, end: 18100), at: now))
        XCTAssertEqual(state.change(for: week(33), at: now)?.points, 3)
        state.record(reading(180, session(29, end: 18100)))
        XCTAssertEqual(state.change(for: session(29, end: 18100), at: start.addingTimeInterval(180))?.points, 1)
        state.record(reading(240, week(40)))
        XCTAssertNil(state.change(for: week(40), at: start.addingTimeInterval(240)))
    }

    func testMissingDatesDropsAndChangedWindowsRestartComparison() {
        var state = ProviderState(usage: reading(0, session(10)))
        state.record(reading(60, session(30)))
        state.record(reading(65, session(12)))
        XCTAssertNil(state.change(for: session(12), at: start.addingTimeInterval(65)))
        state.record(reading(80, session(13)))
        XCTAssertEqual(state.change(for: session(13), at: start.addingTimeInterval(80))?.label,
                       "+1 percentage point over <1m")
        state.record(reading(100, session(17, end: 3600)))
        XCTAssertTrue(state.samples.isEmpty)
        state.record(reading(120, session(18, end: 7200)))
        XCTAssertTrue(state.samples.isEmpty)
    }

    func testStaleReadingsErrorsAndClockChangesAreQuiet() {
        var state = ProviderState(usage: reading(0, session(20)))
        state.record(reading(60, session(25)))
        let later = start.addingTimeInterval(120)
        state.error = "Temporary error"
        XCTAssertNil(state.change(for: session(25), at: later))
        state.record(reading(120, session(30)))
        XCTAssertNil(state.error)
        XCTAssertEqual(state.change(for: session(30), at: later)?.points, 10)
        XCTAssertNil(state.change(for: session(30), at: later.addingTimeInterval(1800)))
        state.record(reading(1921, session(40)))
        XCTAssertTrue(state.samples.isEmpty)
        state.record(reading(1921, session(50)))
        XCTAssertTrue(state.samples.isEmpty)
        state.record(reading(5, session(60)))
        XCTAssertTrue(state.samples.isEmpty)
    }

    func testMonthlySpendingRequiresAnUnchangedCap() throws {
        func monthly(_ percent: Double, _ cap: Double?) -> UsageLimit {
            UsageLimit(name: .monthly, utilization: percent, resetTime: nil,
                       isUnlimited: cap == nil, monthlyLimit: cap)
        }
        var state = ProviderState(usage: reading(0, monthly(30, nil)))
        state.record(reading(60, monthly(40, nil)))
        XCTAssertTrue(state.samples.isEmpty)
        state.record(reading(120, monthly(45, 6000)))
        XCTAssertTrue(state.samples.isEmpty)
        state.record(reading(180, monthly(50, 9000)))
        XCTAssertTrue(state.samples.isEmpty)
        state.record(reading(240, monthly(50.01, 9000)))
        let small = try XCTUnwrap(state.change(for: monthly(50.01, 9000), at: start.addingTimeInterval(240)))
        XCTAssertEqual(small.points, 0.01, accuracy: 0.0001)
        XCTAssertTrue(small.label.hasPrefix("<"))
        state.record(reading(300, monthly(105, 9000)))
        XCTAssertEqual(state.change(for: monthly(105, 9000), at: start.addingTimeInterval(300))?.points, 50)
        state.record(reading(360, monthly(106, nil)))
        XCTAssertTrue(state.samples.isEmpty)
    }
}
