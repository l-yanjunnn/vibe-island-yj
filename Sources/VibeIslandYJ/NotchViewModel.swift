import SwiftUI
import Combine

class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    @Published var isHovering = false
    @Published var sessionStore: SessionStore

    var approvalManager: ApprovalManager?
    var soundManager: SoundManager?

    private var collapseTimer: AnyCancellable?
    private var autoCollapseTimer: AnyCancellable?

    init(sessionStore: SessionStore) {
        self.sessionStore = sessionStore
    }

    // MARK: - Notch geometry

    var collapsedWidth: CGFloat { 200 }
    var collapsedHeight: CGFloat { 32 }

    var expandedWidth: CGFloat { 360 }
    var expandedHeight: CGFloat {
        let sessions = sessionStore.sessions
        var height: CGFloat = 48 + 16
        for s in sessions {
            height += s.status == .waitingApproval ? 120 : 72
        }
        return min(max(height, 120), 500)
    }

    var currentWidth: CGFloat { isExpanded ? expandedWidth : collapsedWidth }
    var currentHeight: CGFloat { isExpanded ? expandedHeight : collapsedHeight }

    // MARK: - Derived state

    var activeCount: Int {
        sessionStore.sessions.filter { $0.status == .running || $0.status == .waitingApproval }.count
    }

    var needsAttentionCount: Int {
        sessionStore.sessions.filter { $0.status == .waitingApproval || $0.status == .error }.count
    }

    var hasPendingApprovals: Bool {
        sessionStore.sessions.contains { $0.status == .waitingApproval && $0.pendingApprovalId != nil }
    }

    var summaryText: String {
        let total = sessionStore.sessions.count
        if total == 0 { return "No sessions" }
        let active = activeCount
        if active == 0 { return "\(total) sessions — all quiet" }
        return "\(active) active · \(total) total"
    }

    var allSessionsDone: Bool {
        let sessions = sessionStore.sessions
        return !sessions.isEmpty && sessions.allSatisfy { $0.status == .done }
    }

    // MARK: - User interaction (hover)

    func mouseEntered() {
        isHovering = true
        collapseTimer?.cancel()
        autoCollapseTimer?.cancel()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            isExpanded = true
        }
    }

    func mouseExited() {
        isHovering = false
        collapseTimer?.cancel()

        // DON'T collapse if there are pending approvals
        guard !hasPendingApprovals else {
            print("[NotchVM] Staying open — pending approvals exist")
            return
        }

        collapseTimer = Just(())
            .delay(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.isHovering, !self.hasPendingApprovals else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    self.isExpanded = false
                }
            }
    }

    // MARK: - Auto behaviors (triggered by events)

    /// Auto-expand: called when an event needs attention
    func autoExpand(reason: String) {
        print("[NotchVM] Auto-expand: \(reason)")
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            isExpanded = true
        }
    }

    /// Auto-collapse: called after an approval is resolved or a brief notification
    func autoCollapse(delay: TimeInterval = 1.5) {
        guard !hasPendingApprovals else { return }

        autoCollapseTimer?.cancel()
        autoCollapseTimer = Just(())
            .delay(for: .seconds(delay), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.isHovering, !self.hasPendingApprovals else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    self.isExpanded = false
                }
            }
    }

    /// Pulse expand: briefly expand then collapse (for completion notifications)
    func pulseExpand() {
        autoExpand(reason: "pulse notification")
        autoCollapse(delay: 3.0)
    }
}
