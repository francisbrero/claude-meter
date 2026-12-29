import AppKit
import XCTest

final class UsageTests: XCTestCase {
    func testClaudeWindowsAndSonnetAliases() throws {
        let json = """
        {"five_hour":{"utilization":29.9,"resets_at":"2026-02-01T04:05:06.123Z"},
         "seven_day":{"utilization":70,"resets_at":"2026-02-01T04:05:06Z"},
         "seven_day_opus":{"utilization":18},"seven_day_sonnet":{"utilization":44},
         "sonnet_only":{"utilization":80},"seven_day_cowork":{"utilization":91},
         "extra_usage":{"is_enabled":false}}
        """
        let data = try Provider.claude.parse(Data(json.utf8), status: 200)
        XCTAssertEqual(data.limits.map(\.name), [.session, .weekly, .opus, .sonnet, .cowork])
        XCTAssertEqual(data.limits[3].utilization, 44)
        XCTAssertEqual(data.featured(for: .auto)?.name, .cowork)
        XCTAssertEqual(data.featured(for: .session)?.displayValue, "29%")
        XCTAssertEqual(data.featured(for: .weekly)?.color, .systemOrange)
        let session = try XCTUnwrap(data.limits[0].resetTime)
        let week = try XCTUnwrap(data.limits[1].resetTime)
        XCTAssertEqual(session.timeIntervalSince(week), 0.123, accuracy: 0.001)
    }

    func testClaudeCreditPlans() throws {
        let json = """
        {"five_hour":null,"seven_day":null,"sonnet_only":{"utilization":15},
         "extra_usage":{"is_enabled":true,"utilization":50,"used_credits":3000,"monthly_limit":6000}}
        """
        let data = try Provider.claude.parse(Data(json.utf8), status: 200)
        XCTAssertEqual(data.limits.map(\.name), [.sonnet, .monthly])
        let monthly = try XCTUnwrap(data.featured(for: .weekly))
        XCTAssertEqual(monthly.displayValue, "50%")
        XCTAssertEqual(monthly.spending, "$30 of $60")
        XCTAssertEqual(monthly.resetTime, Calendar.current.dateInterval(of: .month, for: Date())?.end)
    }

    func testUnlimitedSpendAndThresholds() throws {
        for (cents, label, color) in [(0, "$0", NSColor.systemGreen), (20_000, "$200", .systemOrange),
                                      (123_000, "$1.2k", .systemRed), (200_000, "$2.0k", .labelColor)] {
            let json = #"{"extra_usage":{"is_enabled":true,"used_credits":\#(cents),"monthly_limit":null}}"#
            let data = try Provider.claude.parse(Data(json.utf8), status: 200)
            let limit = try XCTUnwrap(data.featured(for: .weekly))
            XCTAssertEqual(limit.displayValue, label)
            XCTAssertEqual(limit.color, color)
            XCTAssertFalse(limit.hasCap)
            XCTAssertEqual(data.featured(for: .auto)?.displayValue, label)
        }
    }

    func testCodexWindowsAndMissingReset() throws {
        let json = """
        {"rate_limit":{"primary_window":{"used_percent":0,"reset_at":1200},"secondary_window":{"used_percent":90}},
         "code_review_rate_limit":{"primary_window":{"used_percent":67}}}
        """
        let data = try Provider.codex.parse(Data(json.utf8), status: 200)
        XCTAssertEqual(data.limits.map(\.name), [.session, .weekly, .review])
        XCTAssertEqual(data.featured(for: .session)?.resetTime, Date(timeIntervalSince1970: 1200))
        XCTAssertNil(data.featured(for: .weekly)?.resetTime)
        XCTAssertEqual(data.featured(for: .weekly)?.color, .systemRed)
    }

    func testNoLimitsAndFailedResponsesAreNotZeroUsage() {
        for provider in Provider.allCases {
            for status in [401, 403, 429, 500, 200] {
                XCTAssertThrowsError(try provider.parse(Data("{}".utf8), status: status))
            }
        }
    }

    func testMissingScopeAndIncompleteUsage() throws {
        let error = Data(#"{"error":{"message":"Missing scope user:profile"}}"#.utf8)
        XCTAssertThrowsError(try Provider.claude.parse(error, status: 403)) {
            guard case ProviderError.missingScope = $0 else { return XCTFail($0.localizedDescription) }
        }
        let json = """
        {"five_hour":{"utilization":null},
         "extra_usage":{"is_enabled":true,"used_credits":350,"monthly_limit":1000}}
        """
        let data = try Provider.claude.parse(Data(json.utf8), status: 200)
        XCTAssertEqual(data.limits.map(\.displayValue), ["35%"])
    }

    func testKeychainAndFileFormats() {
        let claude = Data(#"{"claudeAiOauth":{"accessToken":"sample"}}"#.utf8)
        XCTAssertEqual(KeychainService.token(in: claude, for: .claude), "sample")
        for value in [#"{"tokens":{"access_token":"sample"}}"#, #"{"access_token":"sample"}"#, #"{"token":"sample"}"#] {
            XCTAssertEqual(KeychainService.token(in: Data(value.utf8), for: .codex), "sample")
        }
        let raw = Data("sample\n".utf8)
        XCTAssertEqual(KeychainService.token(in: raw, for: .codex, allowPlainText: true), "sample")
        XCTAssertNil(KeychainService.token(in: raw, for: .codex))
        XCTAssertNil(KeychainService.token(in: Data("{}".utf8), for: .codex, allowPlainText: true))
    }

    func testLegacyCacheAndExpiry() throws {
        let cache = UsageCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: cache.directory) }
        let json = """
        {"date":\(Date().timeIntervalSinceReferenceDate),"limits":[{"name":"Weekly","utilization":60},
         {"name":"Monthly ($100 spent)","utilization":0,"isUnlimited":true,"creditsUsed":10000}]}
        """
        var usage = try JSONDecoder().decode(UsageData.self, from: Data(json.utf8))
        cache.save(usage, for: .claude)
        let cached = try XCTUnwrap(cache.load(.claude))
        XCTAssertEqual(cached.limits.map(\.displayValue), ["60%", "$100"])
        usage.date = Date(timeIntervalSinceNow: -3601)
        cache.save(usage, for: .claude)
        XCTAssertNil(cache.load(.claude))
    }
}
