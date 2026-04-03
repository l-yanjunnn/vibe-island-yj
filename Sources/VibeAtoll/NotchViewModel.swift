import SwiftUI
import Combine

/// Detects physical notch geometry from NSScreen
struct NotchGeometry {
    let width: CGFloat
    let height: CGFloat
    let centerX: CGFloat
    let screenMaxY: CGFloat
    let hasNotch: Bool

    static func detect() -> NotchGeometry {
        guard let screen = NSScreen.main else {
            return .init(width: 185, height: 32, centerX: 864, screenMaxY: 1117, hasNotch: false)
        }

        if let topLeft = screen.auxiliaryTopLeftArea,
           let topRight = screen.auxiliaryTopRightArea {
            let notchLeft = topLeft.maxX
            let notchRight = topRight.minX
            return NotchGeometry(
                width: notchRight - notchLeft,
                height: screen.frame.maxY - max(topLeft.minY, topRight.minY),
                centerX: (notchLeft + notchRight) / 2,
                screenMaxY: screen.frame.maxY,
                hasNotch: true
            )
        }

        // No notch (external display) — use center of screen, simulated notch size
        return NotchGeometry(
            width: 185,
            height: 32,
            centerX: screen.frame.midX,
            screenMaxY: screen.frame.maxY,
            hasNotch: false
        )
    }
}

class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    @Published var isHovering = false
    @Published var sessionStore: SessionStore

    var approvalManager: ApprovalManager?
    var soundManager: SoundManager?

    let notch: NotchGeometry

    private var collapseTimer: AnyCancellable?
    private var autoCollapseTimer: AnyCancellable?

    init(sessionStore: SessionStore) {
        self.sessionStore = sessionStore
        self.notch = NotchGeometry.detect()
    }

    // MARK: - Notch geometry — matched to physical notch

    /// Wing width on each side of the notch
    var wingWidth: CGFloat { 140 }

    /// Collapsed: notch width + two wings extending left and right
    var collapsedWidth: CGFloat { notch.width + wingWidth * 2 }
    var collapsedHeight: CGFloat { notch.height }  // same height as physical notch

    /// Expanded: wider panel drops down from the notch
    var expandedWidth: CGFloat { max(collapsedWidth, 420) }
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

    /// Corner radius: collapsed matches the notch's tight corners, expanded gets larger
    var cornerRadius: CGFloat { isExpanded ? 20 : 10 }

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

        guard !hasPendingApprovals else { return }

        collapseTimer = Just(())
            .delay(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.isHovering, !self.hasPendingApprovals else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    self.isExpanded = false
                }
            }
    }

    // MARK: - Auto behaviors

    func autoExpand(reason: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            isExpanded = true
        }
    }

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

    func pulseExpand() {
        autoExpand(reason: "pulse notification")
        autoCollapse(delay: 3.0)
    }
}
