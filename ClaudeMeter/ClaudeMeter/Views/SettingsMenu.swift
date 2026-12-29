import ServiceManagement
import SwiftUI

struct SettingsMenu: View {
    @AppStorage("notifyOnReset") private var notifyOnReset = true
    @State private var launchAtLogin = false
    @State private var loginError = false

    var body: some View {
        Menu {
            Toggle("Notify When a Full Limit Resets", isOn: $notifyOnReset)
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
