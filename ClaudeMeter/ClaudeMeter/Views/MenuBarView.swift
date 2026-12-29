import SwiftUI

struct MenuBarView: View {
    @ObservedObject var manager: UsageManager
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { clock in
            VStack(spacing: 12) {
                header(now: clock.date)
                if manager.states.isEmpty {
                    emptyState
                } else {
                    providerList(now: clock.date)
                }
                HStack {
                    Label(manager.iconOnly ? "On hover" : "Menu bar", systemImage: "menubar.rectangle")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Menu bar display", selection: $manager.displayMode) {
                        Text("5 hours").tag(DisplayMode.session)
                        Text("Weekly").tag(DisplayMode.weekly)
                        Text("Auto").tag(DisplayMode.auto)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .help("Auto shows the highest percentage used for each provider")
                    .fixedSize()
                }
                .padding(.horizontal, 4)
            }
            .padding(14)
            .frame(width: 352)
            .fixedSize(horizontal: false, vertical: true)
            .background(Color(white: scheme == .light ? 0.94 : 0.09).opacity(0.88))
        }
    }

    private func status(at now: Date) -> String {
        if manager.isRefreshing { return "Updating…" }
        let states = manager.states.values
        guard states.allSatisfy({ $0.error == nil }),
              let last = states.compactMap({ $0.usage?.date }).max() else { return "" }
        return last.age(at: now)
    }

    private func header(now: Date) -> some View {
        HStack(spacing: 8) {
            Text("AI Meter")
                .font(.system(size: 18, weight: .semibold))
            Text(status(at: now))
                .foregroundStyle(.secondary)
                .font(.callout)
            Spacer()
            Button {
                Task { await manager.refresh() }
            } label: {
                ZStack {
                    if manager.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .frame(width: 28, height: 28)
                .contentShape(Circle())
            }
            .accessibilityLabel("Refresh usage")
            .help("Refresh usage (⌘R)")
            .keyboardShortcut("r")
            .buttonStyle(.plain)
            .disabled(manager.isRefreshing)
            SettingsMenu(manager: manager)
        }
        .padding(.horizontal, 4)
    }

    private func providerList(now: Date) -> some View {
        let cards = VStack(spacing: 10) {
            ForEach(Provider.allCases, id: \.self) { provider in
                if let state = manager.states[provider] {
                    ProviderCard(provider: provider, state: state, mode: manager.displayMode, now: now)
                }
            }
        }
        return ViewThatFits(in: .vertical) {
            cards.fixedSize(horizontal: false, vertical: true)
            ScrollView { cards }.frame(height: 510)
        }
        .frame(maxHeight: 510)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            if manager.isRefreshing {
                Text("Checking connected accounts…")
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "terminal")
                    .font(.title)
                Text("Connect an account").font(.headline)
                Text("Run `claude` or `codex` in Terminal to sign in, then refresh usage.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .cardBackground()
    }
}

private struct ProviderCard: View {
    let provider: Provider
    let state: ProviderState
    let mode: DisplayMode
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            let featured = state.usage?.featured(for: mode)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) {
                        Image(nsImage: provider.icon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 21, height: 21)
                            .foregroundStyle(provider == .claude ? Color(red: 0.86, green: 0.43, blue: 0.29) : .blue)
                            .accessibilityHidden(true)
                        Text(provider.name).font(.system(size: 16, weight: .semibold))
                    }
                    if let featured {
                        details(featured)
                    } else if state.error == nil {
                        Text("Loading usage…").foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if let featured { gauge(featured) }
            }
            .accessibilityElement(children: .combine)

            ForEach(state.usage?.limits ?? []) { limit in
                if limit.id != featured?.id {
                    VStack(spacing: 6) {
                        HStack {
                            details(limit)
                            Spacer(minLength: 0)
                            Text(limit.displayValue)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                                .foregroundStyle(limit.hasCap ? .primary : Color(nsColor: limit.color))
                        }
                        if limit.hasCap {
                            GeometryReader { bounds in
                                Capsule().fill(Color(nsColor: limit.color))
                                    .frame(width: bounds.size.width * limit.fraction)
                            }
                            .frame(height: 5)
                            .background(.primary.opacity(0.08), in: Capsule())
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if let error = state.error {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(error)
                        if let date = state.usage?.date { Text(date.age(at: now)) }
                    }
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .cardBackground()
    }

    private func details(_ limit: UsageLimit) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(limit.title).fontWeight(.medium)
                if let date = limit.resetTime {
                    Text("·  \(date.resetLabel(at: now))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .help(date.formatted())
                }
            }
            if let spending = limit.spending {
                Text(spending).font(.callout).foregroundStyle(.secondary)
            }
            if let change = state.change(for: limit, at: now) {
                Text(change.label).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func gauge(_ limit: UsageLimit) -> some View {
        let color = Color(nsColor: limit.color)
        if limit.hasCap {
            ZStack {
                Circle().stroke(.primary.opacity(0.08), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: limit.fraction)
                    .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(limit.displayValue)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 54, height: 54)
            .padding(3)
        } else {
            Text(limit.displayValue)
                .font(.title2.bold())
                .foregroundStyle(color)
        }
    }
}

private extension View {
    func cardBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return background(.background, in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.06)))
    }
}

extension Provider {
    @MainActor
    var icon: NSImage {
        let symbol = self == .claude ? "sun.max" : "terminal"
        let image = NSImage(named: "\(rawValue)-icon")
            ?? NSImage(systemSymbolName: symbol, accessibilityDescription: name)
        image?.isTemplate = true
        return image ?? NSImage()
    }
}

#if DEBUG
#Preview {
    MenuBarView(manager: UsageManager(states: [
        .claude: ProviderState(usage: UsageData(limits: [
            UsageLimit(name: .session, utilization: 26, resetTime: .now.addingTimeInterval(13620)),
            UsageLimit(name: .weekly, utilization: 42, resetTime: .now.addingTimeInterval(349200))
        ]))
    ], client: UsageClient(accessToken: { _ in nil })))
}
#endif
