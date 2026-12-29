import ServiceManagement
import SwiftUI

struct SettingsMenu: View {
    @ObservedObject var manager: UsageManager
    @AppStorage("notifyOnReset") private var notifyOnReset = true
    @State private var launchAtLogin = false
    @State private var loginError = false

    var body: some View {
        Menu {
            Toggle("Icon Only in Menu Bar", isOn: $manager.iconOnly)
            Picker("Refresh Interval", selection: $manager.refreshInterval) {
                ForEach(UsageManager.intervals, id: \.self) { interval in
                    Text("\(Int(interval / 60)) minutes").tag(interval)
                }
            }
            .pickerStyle(.menu)
            Divider()
            Menu("Usage Warnings") {
                ForEach(UsageManager.warningLevels, id: \.self) { level in
                    Toggle("\(level)%", isOn: Binding(
                        get: { manager.thresholds.contains(level) },
                        set: { enabled in
                            if enabled { manager.thresholds.insert(level) }
                            else { manager.thresholds.remove(level) }
                        }
                    ))
                }
            }
            Toggle("Notify When a Full Limit Resets", isOn: $notifyOnReset)
            Divider()
            Toggle("Launch at Login", isOn: Binding(get: { launchAtLogin }, set: { setLogin($0) }))
            Divider()
            Button("Quit AI Meter") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Label("Settings", systemImage: "gearshape")
                .labelStyle(.iconOnly)
                .frame(width: 28, height: 28)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings")
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
        .alert("Check Login Items in System Settings", isPresented: $loginError) {
            Button("OK", role: .cancel) {}
        }
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = true
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
        if enabled != launchAtLogin { loginError = true }
    }
}
