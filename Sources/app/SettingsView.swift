import SwiftUI

struct SettingsView: View {
    @ObservedObject private var settings = AppSettingsStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Stream Vibe Settings")
                .font(.system(size: 22, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 14) {
                Toggle("Enable notch overlay", isOn: $settings.overlayEnabled)
                Toggle("Show on all spaces and full-screen apps", isOn: $settings.showOnAllSpaces)
            }
            .toggleStyle(.switch)

            VStack(alignment: .leading, spacing: 8) {
                Text("Bridge")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text(AppSupportPaths.baseDirectory.appendingPathComponent("agent-bridge.sock").path)
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()
        }
        .padding(22)
        .frame(minWidth: 420, minHeight: 240, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
