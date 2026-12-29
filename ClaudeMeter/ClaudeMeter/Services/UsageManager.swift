import Combine
import Foundation

struct ProviderState {
    var usage: UsageData?
    var error: String?
}

@MainActor
final class UsageManager: ObservableObject {
    static let intervals: [TimeInterval] = [120, 300, 600]
    static let warningLevels = [50, 70, 80, 90, 95, 100]

    @Published private(set) var states: [Provider: ProviderState]
    @Published private(set) var isRefreshing = false
    @Published var displayMode: DisplayMode {
        didSet { defaults.set(displayMode.rawValue, forKey: "menuBarDisplayMode") }
    }
    @Published var iconOnly: Bool {
        didSet { defaults.set(iconOnly, forKey: "iconOnly") }
    }
    @Published var refreshInterval: TimeInterval {
        didSet { defaults.set(refreshInterval, forKey: "refreshInterval") }
    }
    @Published var thresholds: Set<Int> {
        didSet { defaults.set(thresholds.sorted(), forKey: "usageWarnings") }
    }

    private let defaults: UserDefaults
    private let client: UsageClient
    private let cache: UsageCache
    private var alerts: NotificationManager

    init(states: [Provider: ProviderState] = [:], defaults: UserDefaults = .standard,
         client: UsageClient = UsageClient(), cache: UsageCache = UsageCache(),
         alerts: NotificationManager = NotificationManager()) {
        self.states = states
        self.defaults = defaults
        self.client = client
        self.cache = cache
        self.alerts = alerts
        displayMode = defaults.string(forKey: "menuBarDisplayMode").flatMap(DisplayMode.init) ?? .weekly
        iconOnly = defaults.bool(forKey: "iconOnly")
        let interval = defaults.double(forKey: "refreshInterval")
        refreshInterval = Self.intervals.contains(interval) ? interval : Self.intervals[0]
        let saved = defaults.array(forKey: "usageWarnings") as? [Int]
        thresholds = saved.map { Set($0).intersection(Self.warningLevels) } ?? NotificationManager.defaultWarnings
    }

    func refresh() async {
        // A wake, timer and manual refresh can coincide. Share the in-flight work.
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        await withTaskGroup(of: (Provider, ProviderState?).self) { group in
            for provider in Provider.allCases {
                let previous = states[provider]
                group.addTask { [cache, client] in
                    guard let token = client.accessToken(provider) else { return (provider, nil) }
                    var state = previous ?? ProviderState(usage: cache.load(provider))
                    if previous == nil {
                        await self.showInitial(state, for: provider)
                    }
                    do {
                        let usage = try await client.fetch(provider, token: token)
                        try Task.checkCancellation()
                        cache.save(usage, for: provider)
                        state = ProviderState(usage: usage)
                    } catch {
                        state.error = error.localizedDescription
                    }
                    return (provider, state)
                }
            }

            for await (provider, state) in group where !Task.isCancelled {
                guard state != nil || states[provider] != nil else { continue }
                states[provider] = state
                if let usage = state?.usage, state?.error == nil {
                    let notifyOnReset = defaults.object(forKey: "notifyOnReset") as? Bool ?? true
                    alerts.check(usage, for: provider, notifyOnReset: notifyOnReset, thresholds: thresholds)
                }
            }
        }
    }

    private func showInitial(_ state: ProviderState, for provider: Provider) {
        alerts.seed(state.usage, for: provider)
        states[provider] = state
    }
}

struct UsageCache {
    var directory = URL.applicationSupportDirectory.appending(path: "AIMeter/Cache", directoryHint: .isDirectory)

    private func file(_ provider: Provider) -> URL {
        directory.appending(path: "\(provider.rawValue).json")
    }

    func load(_ provider: Provider) -> UsageData? {
        guard let data = try? Data(contentsOf: file(provider)),
              let usage = try? JSONDecoder().decode(UsageData.self, from: data),
              !usage.limits.isEmpty, (0..<3600).contains(-usage.date.timeIntervalSinceNow) else { return nil }
        return usage
    }

    func save(_ usage: UsageData, for provider: Provider) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(usage).write(to: file(provider), options: .atomic)
    }
}
