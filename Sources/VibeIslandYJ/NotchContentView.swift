import SwiftUI

// MARK: - Root Notch View

struct NotchContentView: View {
    @ObservedObject var vm: NotchViewModel
    @State private var showConfetti = false

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: vm.isExpanded ? 20 : 16, style: .continuous)
                .fill(.black)
                .shadow(color: .black.opacity(0.4), radius: vm.isExpanded ? 20 : 8, y: 4)

            if vm.isExpanded {
                ExpandedPanel(vm: vm)
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
            } else {
                CollapsedCapsule(vm: vm)
                    .transition(.opacity)
            }

            // Confetti layer
            ConfettiOverlay(isActive: $showConfetti)
        }
        .frame(width: vm.currentWidth, height: vm.currentHeight)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: vm.isExpanded)
        .onChange(of: vm.allSessionsDone) { _, done in
            if done { showConfetti = true }
        }
    }
}

// MARK: - Collapsed state

struct CollapsedCapsule: View {
    @ObservedObject var vm: NotchViewModel

    var body: some View {
        HStack(spacing: 8) {
            if vm.activeCount > 0 {
                PulsingDot(color: vm.needsAttentionCount > 0 ? .orange : .green)
            } else {
                Circle()
                    .fill(.gray.opacity(0.5))
                    .frame(width: 8, height: 8)
            }

            Text(vm.summaryText)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 16)
    }
}

// MARK: - Expanded panel

struct ExpandedPanel: View {
    @ObservedObject var vm: NotchViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("\(vm.sessionStore.sessions.count) sessions")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()

                // Sound toggle
                Button {
                    vm.soundManager?.isEnabled.toggle()
                } label: {
                    Image(systemName: vm.soundManager?.isEnabled == true ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                }
                .buttonStyle(.plain)

                if vm.needsAttentionCount > 0 {
                    Text("\(vm.needsAttentionCount) need attention")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.orange)
                        .padding(.leading, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            // Session list
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(vm.sessionStore.sessions) { session in
                        SessionRow(
                            session: session,
                            approvalManager: vm.approvalManager,
                            onTap: { TerminalJumper.jump(to: session) }
                        )
                    }
                }
                .padding(.horizontal, 10)
            }
            .padding(.bottom, 10)
        }
    }
}

// MARK: - Session row

struct SessionRow: View {
    let session: Session
    var approvalManager: ApprovalManager?
    var onTap: () -> Void
    @State private var isPressed = false

    var body: some View {
        VStack(spacing: 0) {
            // Main row — Button for reliable click handling in NSPanel
            Button {
                print("[SessionRow] Tapped → jumping to \(session.name)")
                onTap()
            } label: {
                HStack(spacing: 10) {
                    statusDot

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(session.name)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)

                            if let tool = session.toolName {
                                Text(tool)
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.5))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(.white.opacity(0.1)))
                            }
                        }

                        Text(session.lastMessage)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }

                    Spacer()

                    // Task progress
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(session.tasksDone)/\(session.tasksTotal)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.4))

                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.1))
                            Capsule().fill(statusColor).frame(width: progressWidth)
                        }
                        .frame(width: 36, height: 3)
                    }

                    // Jump arrow
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(isPressed ? 0.8 : 0.3))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(SessionRowButtonStyle())

            // Approval buttons — shown when waiting for approval
            if session.status == .waitingApproval, let approvalId = session.pendingApprovalId {
                ApprovalButtons(
                    approvalId: approvalId,
                    approval: approvalManager?.pendingApproval(for: session.id),
                    approvalManager: approvalManager
                )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(session.status == .waitingApproval ? .orange.opacity(0.08) : .white.opacity(0.05))
        )
    }

    private var progressWidth: CGFloat {
        guard session.tasksTotal > 0 else { return 0 }
        return 36 * CGFloat(session.tasksDone) / CGFloat(session.tasksTotal)
    }

    @ViewBuilder
    private var statusDot: some View {
        switch session.status {
        case .running:
            PulsingDot(color: .green)
        case .waitingApproval:
            PulsingDot(color: .orange)
        case .error:
            Circle().fill(.red).frame(width: 8, height: 8)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.green.opacity(0.7))
        case .idle:
            Circle().fill(.gray.opacity(0.4)).frame(width: 8, height: 8)
        }
    }

    private var statusColor: Color {
        switch session.status {
        case .running:          return .green
        case .waitingApproval:  return .orange
        case .done:             return .green.opacity(0.7)
        case .error:            return .red
        case .idle:             return .gray
        }
    }
}

// MARK: - Session row button style (hover highlight + press feedback)

struct SessionRowButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? .white.opacity(0.12) : isHovered ? .white.opacity(0.06) : .clear)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

// MARK: - Approval buttons

struct ApprovalButtons: View {
    let approvalId: String
    let approval: PendingApproval?
    var approvalManager: ApprovalManager?

    var body: some View {
        VStack(spacing: 6) {
            // Description of what's being requested
            if let approval {
                Text(approval.description)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.orange.opacity(0.8))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }

            HStack(spacing: 8) {
                Button {
                    approvalManager?.deny(requestId: approvalId)
                } label: {
                    Text("Deny")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(.white.opacity(0.1)))
                }
                .buttonStyle(.plain)

                Button {
                    approvalManager?.allow(requestId: approvalId)
                } label: {
                    Text("Allow")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(.green.opacity(0.6)))
                }
                .buttonStyle(.plain)

                Button {
                    approvalManager?.allowAll(requestId: approvalId)
                } label: {
                    Text("Always")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.green.opacity(0.8))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(.green.opacity(0.15)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }
}

// MARK: - Pulsing dot animation

struct PulsingDot: View {
    let color: Color
    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.3))
                .frame(width: 14, height: 14)
                .scaleEffect(isPulsing ? 1.3 : 1.0)
                .opacity(isPulsing ? 0 : 0.5)

            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }
}
