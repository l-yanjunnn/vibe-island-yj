import SwiftUI

/// Lightweight confetti burst — triggered when all sessions complete
struct ConfettiOverlay: View {
    @Binding var isActive: Bool
    @State private var particles: [ConfettiParticle] = []

    var body: some View {
        ZStack {
            ForEach(particles) { p in
                Circle()
                    .fill(p.color)
                    .frame(width: p.size, height: p.size)
                    .offset(x: p.x, y: p.y)
                    .opacity(p.opacity)
                    .rotationEffect(.degrees(p.rotation))
            }
        }
        .allowsHitTesting(false)
        .onChange(of: isActive) { _, active in
            if active { trigger() }
        }
    }

    private func trigger() {
        let colors: [Color] = [.green, .blue, .orange, .pink, .purple, .yellow, .mint]
        particles = (0..<40).map { i in
            ConfettiParticle(
                id: i,
                x: CGFloat.random(in: -150...150),
                y: CGFloat.random(in: -20...0),
                size: CGFloat.random(in: 4...8),
                color: colors.randomElement()!,
                opacity: 1.0,
                rotation: Double.random(in: 0...360)
            )
        }

        // Animate particles falling
        withAnimation(.easeOut(duration: 1.5)) {
            particles = particles.map { p in
                var q = p
                q.y += CGFloat.random(in: 80...250)
                q.x += CGFloat.random(in: -40...40)
                q.opacity = 0
                q.rotation += Double.random(in: 90...360)
                return q
            }
        }

        // Cleanup
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            particles = []
            isActive = false
        }
    }
}

struct ConfettiParticle: Identifiable {
    let id: Int
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var color: Color
    var opacity: Double
    var rotation: Double
}
