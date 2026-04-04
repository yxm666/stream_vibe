import SwiftUI

/// Agent card matching Vibe Island's compact design.
struct AgentCard: View {
    private struct DerivedSubagent: Identifiable {
        let id: String
        let name: String
        let task: String
        let latestAction: String
    }

    let run: AgentRun
    let canFocus: Bool
    let canInterrupt: Bool
    let onFocus: () -> Void
    let onInterrupt: () -> Void
    let onApprove: (Bool) -> Void
    let onAnswer: (String) -> Void

    @State private var answerText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                statusIndicator

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(run.title)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.textPrimary)
                                .lineLimit(2)

                            if let detail = run.detail, !detail.isEmpty {
                                Text(detail)
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundColor(Theme.textMuted)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 8)

                        headerChips
                    }

                    if let summary = contextSummaryText {
                        Text(summary)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                            .lineLimit(2)
                    }

                    if let action = primaryActionText {
                        Text(action)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.statusBlue)
                            .lineLimit(1)
                    }

                    if !derivedSubagents.isEmpty {
                        subagentSection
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
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(run.hasPendingInteraction ? Theme.statusYellow.opacity(0.08) : Theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(cardBorderColor, lineWidth: 1)
        )
    }

    // MARK: - Layout Blocks

    private var statusIndicator: some View {
        ZStack {
            Circle()
                .fill(statusColor.opacity(0.18))
                .frame(width: 18, height: 18)

            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
        }
        .padding(.top, 4)
    }

    private var headerChips: some View {
        HStack(spacing: 6) {
            chip(run.provider.displayName)
            if let terminalLink = run.terminalLink {
                chip(terminalLink.terminalType.displayName)
            }
            chip(run.status.displayLabel)
            chip(relativeTime)
        }
    }

    @ViewBuilder
    private var subagentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)

                Text("Subagents (\(derivedSubagents.count))")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(derivedSubagents) { subagent in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 8, height: 8)

                            Text(subagent.name)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.textPrimary)

                            Text("(\(subagent.task))")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.textSecondary)
                                .lineLimit(1)

                            Spacer(minLength: 8)

                            Text(relativeTime)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.textMuted)
                                .monospacedDigit()
                        }

                        HStack(alignment: .top, spacing: 8) {
                            Text("└")
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundColor(Theme.textMuted)

                            Text(subagent.latestAction)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.textMuted)
                                .lineLimit(1)
                        }
                        .padding(.leading, 15)
                    }
                }
            }
            .padding(12)
            .background(Theme.inlinePanel.opacity(0.88))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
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

    private var cardBorderColor: Color {
        if run.hasPendingInteraction {
            return Theme.statusYellow.opacity(0.5)
        }

        return Theme.borderColor.opacity(0.24)
    }

    private var contextSummaryText: String? {
        let summary = run.latestMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let summary, !summary.isEmpty else { return nil }

        if let action = run.currentAction?.trimmingCharacters(in: .whitespacesAndNewlines),
           !action.isEmpty,
           action == summary {
            return nil
        }

        return summary
    }

    private var primaryActionText: String? {
        if let action = run.currentAction?.trimmingCharacters(in: .whitespacesAndNewlines),
           !action.isEmpty {
            return action
        }

        guard run.status == .running || run.status == .starting else { return nil }
        return formattedActivityText(run.recentActivities.first)
    }

    private var derivedSubagents: [DerivedSubagent] {
        guard shouldShowSubagents else { return [] }

        let name = inferredSubagentName
        let task = inferredSubagentTask
        let action = inferredSubagentAction

        guard !task.isEmpty, !action.isEmpty else { return [] }

        return [
            DerivedSubagent(
                id: "\(run.id)-derived-subagent",
                name: name,
                task: task,
                latestAction: action
            )
        ]
    }

    private var shouldShowSubagents: Bool {
        !run.plan.isEmpty
            || !run.recentActivities.isEmpty
            || extractSubagentName(from: run.latestMessage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") != nil
            || run.detail?.localizedCaseInsensitiveContains("subagent") == true
    }

    private var inferredSubagentName: String {
        if let summary = run.latestMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
           let name = extractSubagentName(from: summary) {
            return name
        }

        if run.detail?.localizedCaseInsensitiveContains("subagent") == true {
            return "general-purpose"
        }

        return "general-purpose"
    }

    private var inferredSubagentTask: String {
        if let firstPlan = run.plan.first?.trimmingCharacters(in: .whitespacesAndNewlines),
           !firstPlan.isEmpty {
            return firstPlan
        }

        if let action = run.currentAction?.trimmingCharacters(in: .whitespacesAndNewlines),
           !action.isEmpty {
            return action
        }

        if let detail = run.detail?.trimmingCharacters(in: .whitespacesAndNewlines),
           !detail.isEmpty {
            return detail
        }

        if let summary = contextSummaryText {
            return summary
        }

        return run.title
    }

    private var inferredSubagentAction: String {
        if let activity = formattedActivityText(run.recentActivities.first) {
            return activity
        }

        if let action = primaryActionText {
            return action
        }

        return contextSummaryText ?? run.status.displayLabel
    }

    private func extractSubagentName(from summary: String) -> String? {
        let suffix = " is running"
        guard summary.hasSuffix(suffix) else { return nil }

        let name = String(summary.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    private func formattedActivityText(_ activity: AgentActivity?) -> String? {
        guard let activity else { return nil }

        let prefix: String
        switch activity.type.lowercased() {
        case "read":
            prefix = "Read"
        case "edit", "write":
            prefix = "Edit"
        case "bash":
            prefix = "Command"
        case "think":
            prefix = "Thinking"
        default:
            prefix = "Action"
        }

        return "\(prefix): \(activity.description)"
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
