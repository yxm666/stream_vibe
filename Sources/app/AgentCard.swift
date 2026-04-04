import SwiftUI

/// Agent card matching Vibe Island's compact design.
struct AgentCard: View {
    let run: AgentRun
    let canFocus: Bool
    let canInterrupt: Bool
    let onFocus: () -> Void
    let onInterrupt: () -> Void
    let onApprove: (Bool) -> Void
    let onAnswer: (String) -> Void

    @State private var answerText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Row 1: Title + Provider + Terminal + Time
            HStack(alignment: .center, spacing: 10) {
                Text(run.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)

                Spacer()

                HStack(spacing: 6) {
                    chip(run.provider.displayName)
                    if let terminalLink = run.terminalLink {
                        chip(terminalLink.terminalType.displayName)
                    }
                    chip(relativeTime)
                }
            }

            // Row 2: User prompt / description
            if let msg = run.latestMessage, !msg.isEmpty {
                Text(msg)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(Theme.textMuted)
                    .lineLimit(1)
            }

            // Row 3: Current action (blue link style)
            if (run.status == .running || run.status == .starting),
               let action = run.currentAction, !action.isEmpty {
                Text(action)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(Theme.statusBlue)
                    .lineLimit(1)
            }

            // Approval section
            if let approval = run.pendingApproval {
                approvalSection(approval)
            }

            // Question section
            if let question = run.pendingQuestion {
                questionSection(question)
            }

            // Footer: Jump + Stop
            footer
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(run.hasPendingInteraction ? Theme.statusYellow.opacity(0.08) : Theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(run.hasPendingInteraction ? Theme.statusYellow.opacity(0.5) : Color.clear, lineWidth: 1)
        )
    }

    // MARK: - Approval

    private func approvalSection(_ approval: ApprovalRequest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.statusYellow)
                    .font(.system(size: 12))
                Text(approval.summary)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
            }

            if let files = approval.files, !files.isEmpty {
                ForEach(files.prefix(1), id: \.path) { file in
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textMuted)
                        Text(URL(fileURLWithPath: file.path).lastPathComponent)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                        Spacer()
                        if let add = file.additions, add > 0 {
                            Text("+\(add)")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.statusGreen)
                        }
                        if let del = file.deletions, del > 0 {
                            Text("-\(del)")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.statusRed)
                        }
                    }
                    .padding(6)
                    .background(Theme.inlinePanel)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }

            HStack(spacing: 8) {
                shortcutButton("Deny 拒绝", shortcut: approval.denyShortcut ?? "⌘N", fill: Color.white.opacity(0.1)) {
                    onApprove(false)
                }
                shortcutButton("Allow 允许", shortcut: approval.allowShortcut ?? "⌘Y", fill: Theme.statusBlue) {
                    onApprove(true)
                }
            }
        }
    }

    // MARK: - Question

    private func questionSection(_ question: QuestionRequest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question.prompt)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.textPrimary)

            if let options = question.options, !options.isEmpty {
                VStack(spacing: 6) {
                    ForEach(options.prefix(2), id: \.value) { option in
                        shortcutButton(option.label, shortcut: option.shortcut ?? "", fill: Theme.statusBlue) {
                            onAnswer(option.value)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    TextField(question.placeholder ?? "Reply", text: $answerText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(Theme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.inlinePanel)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Button("Send") {
                        onAnswer(answerText)
                        answerText = ""
                    }
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.statusBlue)
                    .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            if canFocus {
                ghostButton("Jump", action: onFocus)
            }
            if canInterrupt {
                ghostButton("Stop", action: onInterrupt)
            }
            Spacer()
        }
    }

    // MARK: - Styles

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundColor(Theme.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Theme.chipBackground)
            .clipShape(Capsule())
    }

    private func shortcutButton(_ title: String, shortcut: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(fill)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func ghostButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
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
