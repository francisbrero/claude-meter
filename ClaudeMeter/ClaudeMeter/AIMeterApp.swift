import Combine
import SwiftUI
import UserNotifications

@main
struct AIMeterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, UNUserNotificationCenterDelegate {
    private let manager = UsageManager()
    private let popover = NSPopover()
    private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var observation: AnyCancellable?
    private var polling: AnyCancellable?
    private var displayed: [Provider: UsageLimit] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        popover.delegate = self
        popover.behavior = .transient
        observation = manager.$states.combineLatest(manager.$displayMode, manager.$isRefreshing, manager.$iconOnly)
            .sink { [weak self] states, mode, refreshing, iconOnly in
                self?.updateStatus(states, mode: mode, refreshing: refreshing, iconOnly: iconOnly)
            }

        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil
        )
        polling = manager.$refreshInterval.removeDuplicates()
            .map { Timer.publish(every: $0, tolerance: 5, on: .main, in: .default).autoconnect() }
            .switchToLatest()
            .sink { [weak self] _ in self?.refresh(after: 0) }

        let uptime = ProcessInfo.processInfo.systemUptime
        refresh(after: uptime < 60 ? max(30 - uptime, 5) : 0)
    }

    // Keep alerts visible when a manual refresh runs with the popover open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completion([.banner, .list, .sound])
    }

    @objc private func didWake() {
        refresh(after: 3)
    }

    private func refresh(after delay: TimeInterval) {
        Task {
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            await manager.refresh()
        }
    }

    private func updateStatus(_ states: [Provider: ProviderState], mode: DisplayMode, refreshing: Bool, iconOnly: Bool) {
        guard let button = item.button else { return }
        let readings = states.compactMapValues { $0.usage?.featured(for: mode) }
        guard readings.isEmpty || readings != displayed || iconOnly != (button.image != nil) else { return }
        displayed = readings

        let title = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        var descriptions = [String]()

        for provider in Provider.allCases {
            guard let limit = readings[provider] else { continue }
            descriptions.append("\(provider.name) \(limit.title) \(limit.displayValue)")
            if iconOnly { continue }
            if title.length > 0 { title.append(NSAttributedString(string: "  ")) }

            let attachment = NSTextAttachment()
            attachment.image = provider.icon
            attachment.bounds = CGRect(x: 0, y: -2, width: 14, height: 14)
            title.append(NSAttributedString(attachment: attachment))
            title.append(NSAttributedString(string: " \(limit.displayValue)",
                                             attributes: [.font: font, .foregroundColor: limit.color]))
        }

        let label = (["AI Meter"] + descriptions).joined(separator: ", ")
        button.setAccessibilityLabel(label)
        button.toolTip = label
        button.attributedTitle = title
        let symbol = refreshing || states.isEmpty || !readings.isEmpty ? "gauge.medium" : "exclamationmark.triangle"
        button.image = title.length == 0 ? NSImage(systemSymbolName: symbol, accessibilityDescription: label) : nil
    }

    @objc private func togglePopover() {
        guard let button = item.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            let host = NSHostingController(rootView: MenuBarView(manager: manager))
            host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
            popover.contentViewController = host
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        // Stop the countdown timeline while the popover is closed.
        popover.contentViewController = nil
    }
}
