import Foundation

enum Provider: String, CaseIterable {
    case claude, codex

    var name: String { rawValue.capitalized }

    private static let userAgent = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        .map { "AIMeter/\($0)" } ?? "AIMeter"

    func request(token: String) -> URLRequest {
        let endpoint = self == .claude
            ? "https://api.anthropic.com/api/oauth/usage"
            : "https://chatgpt.com/backend-api/wham/usage"
        var request = URLRequest(url: URL(string: endpoint)!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        if self == .claude {
            request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    func parse(_ data: Data, status: Int) throws -> UsageData {
        if status != 200 {
            if status == 429 { throw ProviderError.rateLimited }
            if self == .claude, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = json["error"] as? [String: Any], let message = error["message"] as? String,
               message.localizedCaseInsensitiveContains("scope") {
                throw ProviderError.missingScope
            }
            if status == 401 || status == 403 { throw ProviderError.signIn(self) }
            throw ProviderError.http(status)
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let limits: [UsageLimit]
        switch self {
        case .claude: limits = try decoder.decode(ClaudeUsage.self, from: data).limits()
        case .codex: limits = try decoder.decode(CodexUsage.self, from: data).limits
        }
        guard !limits.isEmpty else { throw ProviderError.noLimits }
        return UsageData(limits: limits)
    }
}

enum ProviderError: LocalizedError {
    case signIn(Provider)
    case missingScope
    case http(Int)
    case rateLimited
    case noLimits

    var errorDescription: String? {
        switch self {
        case .signIn(let provider): return "Run ‘\(provider.rawValue)’ in Terminal to sign in again."
        case .missingScope: return "Claude needs permission to read usage. Sign out of Claude Code and sign back in."
        case .http(let code): return "Couldn’t load usage (HTTP \(code))."
        case .rateLimited: return "Rate limited. Will retry automatically."
        case .noLimits: return "No usage limits reported for this account."
        }
    }
}

struct UsageClient {
    private static let sharedSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config)
    }()

    var session: URLSession = sharedSession
    var accessToken: @Sendable (Provider) -> String? = { KeychainService.accessToken(for: $0) }

    func fetch(_ provider: Provider, token: String) async throws -> UsageData {
        let request = provider.request(token: token)
        var attempt = 0
        while true {
            try Task.checkCancellation()
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                return try provider.parse(data, status: http.statusCode)
            } catch ProviderError.rateLimited where attempt < 2 {
                try await Task.sleep(for: .seconds(attempt == 0 ? 10 : 20))
            } catch let error as URLError where attempt < 2 && error.isRetryable {
                try await Task.sleep(for: .seconds(3))
            } catch is DecodingError {
                throw URLError(.cannotParseResponse)
            }
            attempt += 1
        }
    }
}

private extension URLError {
    var isRetryable: Bool {
        [.notConnectedToInternet, .networkConnectionLost, .dnsLookupFailed, .cannotFindHost,
         .cannotConnectToHost, .timedOut, .secureConnectionFailed].contains(code)
    }
}
