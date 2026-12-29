import UserNotifications
import XCTest

private final class StubUsageAPI: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let isClaude = url.host == "api.anthropic.com"
        let auth = request.value(forHTTPHeaderField: "Authorization")
        let status = auth == "Bearer expired" ? 401 : 200
        let percent = auth == "Bearer higher" ? 65 : 42
        let json = isClaude ? #"{"seven_day":{"utilization":\#(percent)}}"#
                            : #"{"rate_limit":{"primary_window":{"used_percent":10}}}"#
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class RefreshTests: XCTestCase {
    private let cache = UsageCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    private let suite = UUID().uuidString

    private func client(tokens: @escaping @Sendable (Provider) -> String?) -> UsageClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubUsageAPI.self]
        return UsageClient(session: URLSession(configuration: config), accessToken: tokens)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: cache.directory)
        UserDefaults.standard.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    @MainActor
    func testDisplayModeSurvivesRelaunch() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        func launch() -> UsageManager { UsageManager(defaults: defaults) }
        XCTAssertEqual(launch().displayMode, .weekly)
        for mode in [DisplayMode.session, .auto, .weekly] {
            launch().displayMode = mode
            XCTAssertEqual(launch().displayMode, mode)
        }
    }

    @MainActor
    func testMenuSettingsSurviveRelaunchIncludingNoWarnings() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        func launch() -> UsageManager { UsageManager(defaults: defaults) }
        let manager = launch()
        XCTAssertFalse(manager.iconOnly)
        XCTAssertEqual(manager.refreshInterval, 120)
        XCTAssertEqual(manager.thresholds, [80, 90])
        manager.iconOnly = true
        manager.displayMode = .auto
        manager.thresholds = [50, 95, 100]
        for interval in [300.0, 600, 120] {
            manager.refreshInterval = interval
            let next = launch()
            XCTAssertEqual(next.refreshInterval, interval)
            XCTAssertTrue(next.iconOnly)
            XCTAssertEqual(next.displayMode, .auto)
            XCTAssertEqual(next.thresholds, [50, 95, 100])
        }
        manager.thresholds.removeAll()
        XCTAssertTrue(launch().thresholds.isEmpty)
        defaults.set(-1, forKey: "refreshInterval")
        defaults.set([50, 50, 101], forKey: "usageWarnings")
        XCTAssertEqual(launch().refreshInterval, 120)
        XCTAssertEqual(launch().thresholds, [50])
    }

    @MainActor
    func testRefreshUsesCurrentWarningChoices() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        var requests: [UNNotificationRequest] = []
        let manager = UsageManager(defaults: defaults, client: client { _ in "higher" }, cache: cache,
                                   alerts: NotificationManager { requests.append($0) })
        manager.thresholds = [50]
        await manager.refresh()
        await manager.refresh()
        XCTAssertEqual(requests.map(\.content.title), ["Claude · Weekly limit"])
    }

    @MainActor
    func testResetRequiresSuccessfulRefreshAndRespectsPreference() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let full = UsageLimit(name: .weekly, utilization: 100, resetTime: Date(timeIntervalSinceNow: -60))
        let previous = UsageData(limits: [full], date: Date(timeIntervalSinceNow: -120))
        for enabled in [nil, false, true] {
            defaults.set(enabled, forKey: "notifyOnReset")
            cache.save(previous, for: .claude)
            var requests: [UNNotificationRequest] = []
            let alerts = NotificationManager { requests.append($0) }
            let expired = client { $0 == .claude ? "expired" : nil }
            let offline = UsageManager(defaults: defaults, client: expired, cache: cache, alerts: alerts)
            await offline.refresh()
            XCTAssertTrue(requests.isEmpty)
            let live = client { $0 == .claude ? "sample" : nil }
            let manager = UsageManager(defaults: defaults, client: live, cache: cache, alerts: alerts)
            await manager.refresh()
            await manager.refresh()
            XCTAssertEqual(requests.map(\.content.title), enabled == false ? [] : ["Claude · Weekly limit reset"])
        }
    }

    @MainActor
    func testConcurrentRefreshesUseOneLookupPerProvider() async throws {
        let reads = XCTestExpectation(description: "One credential read per provider")
        reads.expectedFulfillmentCount = 2
        reads.assertForOverFulfill = true
        let service = client { provider in
            XCTAssertFalse(Thread.isMainThread)
            reads.fulfill()
            return provider.rawValue
        }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let manager = UsageManager(defaults: defaults, client: service, cache: cache)
        async let first: Void = manager.refresh()
        async let second: Void = manager.refresh()
        _ = await (first, second)
        XCTAssertFalse(manager.isRefreshing)
        XCTAssertEqual(manager.states[.claude]?.usage?.featured(for: .auto)?.utilization, 42)
        XCTAssertEqual(manager.states[.codex]?.usage?.featured(for: .auto)?.utilization, 10)
        XCTAssertEqual(cache.load(.claude)?.featured(for: .auto)?.utilization, 42)
        manager.displayMode = .session
        XCTAssertEqual(defaults.string(forKey: "menuBarDisplayMode"), "session")
        XCTAssertEqual(manager.states[.codex]?.usage?.featured(for: manager.displayMode)?.displayValue, "10%")
        let result = await XCTWaiter.fulfillment(of: [reads], timeout: 1)
        XCTAssertEqual(result, .completed)
    }

    @MainActor
    func testFailedRefreshPreservesCacheDateAndHidesUnconfiguredAccounts() async throws {
        let usage = UsageData(limits: [UsageLimit(name: .weekly, utilization: 20, resetTime: nil)],
                              date: Date(timeIntervalSinceNow: -600))
        cache.save(usage, for: .claude)
        cache.save(usage, for: .codex)
        let service = client { $0 == .claude ? "expired" : nil }
        let manager = UsageManager(client: service, cache: cache)
        await manager.refresh()
        XCTAssertNil(manager.states[.codex])
        let state = try XCTUnwrap(manager.states[.claude])
        XCTAssertNotNil(state.error)
        XCTAssertTrue(state.samples.isEmpty)
        XCTAssertEqual(state.usage?.date, usage.date)
        XCTAssertEqual(state.usage?.featured(for: .auto)?.utilization, 20)
        XCTAssertEqual(cache.load(.claude)?.date, usage.date)
    }

    @MainActor
    func testRecentChangesUseOnlySuccessfulReadingsAndStayOutOfTheCache() async throws {
        let then = Date(timeIntervalSinceNow: -600)
        for (provider, kind, value) in [(Provider.claude, UsageLimit.Kind.weekly, 24.0), (.codex, .session, 7)] {
            let limit = UsageLimit(name: kind, utilization: value, resetTime: nil)
            cache.save(UsageData(limits: [limit], date: then), for: provider)
        }
        let manager = UsageManager(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)),
                                   client: client { _ in "sample" }, cache: cache)
        await manager.refresh()
        for (provider, expected) in [(Provider.claude, 18.0), (.codex, 3)] {
            let state = try XCTUnwrap(manager.states[provider])
            let limit = try XCTUnwrap(state.usage?.limits.first)
            let change = try XCTUnwrap(state.change(for: limit, at: .now))
            XCTAssertEqual(change.points, expected)
            XCTAssertEqual(change.elapsed, 600, accuracy: 5)
            let file = cache.directory.appending(path: "\(provider.rawValue).json")
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            XCTAssertEqual(Set(json.keys), ["date", "limits"])
        }
    }
}
