import SwiftUI

/// Agent task row styled to match the expanded notch panel.
struct AgentCard: View {
    let run: AgentRun
    let canFocus: Bool
    let onFocus: () -> Void
    let onInterrupt: () -> Void
    let onApprove: (Bool) -> Void
    let onAnswer: (String) -> Void

    @State private var answerText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Circle()
                    .fill(statusColor.opacity(0.14))
                    .frame(width: 38, height: 38)
                    .overlay(AgentGlyph().scaleEffect(0.72))

                VStack(alignment: .leading, spacing: 5) {
                    Text(run.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)

                    Text(run.latestMessage ?? run.detail ?? run.status.displayLabel)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    chip(run.provider.displayName)

                    if let terminalLink = run.terminalLink {
                        chip(terminalLink.terminalType.displayName)
                    }

                    chip(run.status.displayLabel, tint: statusColor.opacity(0.18))
                    chip(relativeTime)
                }
            }

            if !run.plan.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(run.plan.prefix(3).enumerated()), id: \.offset) { index, step in
                        Text(step)
                            .font(Theme.capsuleFont)
                            .foregroundColor(index == 0 ? Theme.textPrimary : Theme.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Theme.inlinePanel)
                            .clipShape(Capsule())
                    }
                }
            }

            if let approval = run.pendingApproval {
                approvalSection(approval)
            }

            if let question = run.pendingQuestion {
                questionSection(question)
            }

            footer
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.borderColor.opacity(0.45), lineWidth: 1)
        )
    }

    private func approvalSection(_ approval: ApprovalRequest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(approval.summary)
                .font(Theme.bodyFont)
                .foregroundColor(Theme.textPrimary)

            if let command = approval.command, !command.isEmpty {
                Text(command)
                    .font(Theme.codeFont)
                    .foregroundColor(Theme.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.inlinePanel)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            HStack(spacing: 10) {
                primaryButton("Allow", fill: Theme.statusBlue) {
                    onApprove(true)
                }
                primaryButton("Deny", fill: Theme.statusRed) {
                    onApprove(false)
                }
            }
        }
    }

    private func questionSection(_ question: QuestionRequest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(question.prompt)
                .font(Theme.bodyFont)
                .foregroundColor(Theme.textPrimary)

            HStack(spacing: 10) {
                TextField(question.placeholder ?? "Type a reply", text: $answerText)
                    .textFieldStyle(.plain)
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.inlinePanel)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                primaryButton("Send", fill: Theme.statusBlue) {
                    onAnswer(answerText)
                    answerText = ""
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if canFocus {
                ghostButton("Open Terminal", action: onFocus)
            }

            if run.status == .running || run.status == .starting {
                ghostButton("Interrupt", action: onInterrupt)
            }

            Spacer()

            if let projectPath = run.projectPath {
                Text(URL(fileURLWithPath: projectPath).lastPathComponent)
                    .font(Theme.capsuleFont)
                    .foregroundColor(Theme.textMuted)
                    .lineLimit(1)
            }
        }
    }

    private func chip(_ title: String, tint: Color = Theme.chipBackground) -> some View {
        Text(title)
            .font(Theme.capsuleFont)
            .foregroundColor(Theme.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(tint)
            .clipShape(Capsule())
    }

    private func primaryButton(_ title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.buttonFont)
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(fill)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func ghostButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.buttonFont)
                .foregroundColor(Theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Theme.inlinePanel)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var statusColor: Color {
        switch run.status {
        case .starting, .running: return Theme.statusBlue
        case .waitingApproval: return Theme.statusYellow
        case .waitingInput: return Theme.statusOrange
        case .completed: return Theme.statusGreen
        case .failed: return Theme.statusRed
        case .idle: return Theme.statusGray
        }
    }

    private var relativeTime: String {
        let delta = max(0, Int(Date().timeIntervalSince(run.lastUpdated)))
        if delta < 60 { return "<1m" }
        if delta < 3600 { return "\(delta / 60)m" }
        return "\(delta / 3600)h"
    }
}
