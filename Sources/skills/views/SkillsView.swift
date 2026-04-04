import SwiftUI

struct SkillsView: View {
    @ObservedObject private var skillsManager = SkillsManager.shared

    @State private var repositoryInput = ""
    @State private var selectedHosts: Set<ManagedSkillHost> = Set(ManagedSkillHost.allCases)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                installPanel
                hostsPanel
                managedSkillsPanel
            }
            .padding(24)
        }
        .frame(minWidth: 760, minHeight: 620, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            syncSelectedHostsWithAvailability()
        }
        .onReceive(skillsManager.$hostStatuses) { _ in
            syncSelectedHostsWithAvailability()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Skills Manager")
                .font(.system(size: 26, weight: .bold, design: .rounded))

            Text("V1 is kept separate from the notch overlay. It detects supported hosts, installs one GitHub skill repo into native host directories, and tracks health locally.")
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var installPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Install From GitHub")
                .font(.system(size: 14, weight: .semibold))

            TextField("owner/repo or https://github.com/owner/repo", text: $repositoryInput)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 10) {
                ForEach(skillsManager.hostStatuses) { status in
                    Toggle(isOn: binding(for: status.host)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status.host.displayName)
                            Text(status.availabilityReason)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .disabled(!status.isAvailable || skillsManager.isInstalling)
                }
            }

            HStack(spacing: 10) {
                Button(skillsManager.isInstalling ? "Installing…" : "Install Skill") {
                    Task {
                        await skillsManager.installSkill(from: repositoryInput, on: selectedHosts)
                        if skillsManager.lastErrorMessage == nil {
                            repositoryInput = ""
                        }
                    }
                }
                .disabled(skillsManager.isInstalling || repositoryInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Refresh Status") {
                    skillsManager.refresh()
                }
                .disabled(skillsManager.isInstalling)

                Spacer()
            }

            if let error = skillsManager.lastErrorMessage {
                Text(error)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(skillsManager.lastStatusMessage)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var hostsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Detected Hosts")
                .font(.system(size: 14, weight: .semibold))

            ForEach(skillsManager.hostStatuses) { status in
                HStack(alignment: .top, spacing: 12) {
                    Circle()
                        .fill(status.isAvailable ? Color.green : Color.gray)
                        .frame(width: 10, height: 10)
                        .padding(.top, 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(status.host.displayName)
                            .font(.system(size: 13, weight: .semibold))

                        Text(status.availabilityReason)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)

                        Text(status.host.skillsDirectoryURL.path)
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

                    Spacer()
                }
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private var managedSkillsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Managed Skills")
                .font(.system(size: 14, weight: .semibold))

            if skillsManager.managedSkills.isEmpty {
                Text("Nothing managed yet. V1 expects a repo with a root SKILL.md or exactly one skills/*/SKILL.md entry.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                ForEach(skillsManager.managedSkills) { skill in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(skill.name)
                                    .font(.system(size: 16, weight: .bold, design: .rounded))

                                Text(skill.sourceURL)
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }

                            Spacer()

                            Button("Reinstall") {
                                Task { await skillsManager.reinstall(skill) }
                            }
                            .disabled(skillsManager.isInstalling)
                        }

                        Text("Managed source: \(skill.managedRootPath)")
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)

                        ForEach(skill.installations) { installation in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(installation.host.displayName)
                                        .font(.system(size: 12, weight: .semibold))

                                    Spacer()

                                    Text(installation.health.rawValue.capitalized)
                                        .font(.system(size: 11, weight: .medium, design: .rounded))
                                        .foregroundStyle(color(for: installation.health))
                                }

                                if let detail = installation.detail {
                                    Text(detail)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(nsColor: .underPageBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(18)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }

    private func binding(for host: ManagedSkillHost) -> Binding<Bool> {
        Binding(
            get: { selectedHosts.contains(host) },
            set: { isSelected in
                if isSelected {
                    selectedHosts.insert(host)
                } else {
                    selectedHosts.remove(host)
                }
            }
        )
    }

    private func syncSelectedHostsWithAvailability() {
        let availableHosts = Set(skillsManager.hostStatuses.filter { $0.isAvailable }.map(\.host))
        if selectedHosts.isEmpty {
            selectedHosts = availableHosts
            return
        }

        selectedHosts = selectedHosts.intersection(availableHosts)
        if selectedHosts.isEmpty {
            selectedHosts = availableHosts
        }
    }

    private func color(for health: ManagedSkillInstallHealth) -> Color {
        switch health {
        case .installed:
            return .green
        case .missing:
            return .orange
        case .failed, .conflict:
            return .red
        }
    }
}
