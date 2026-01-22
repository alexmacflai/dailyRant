import Foundation
import CoreGraphics
import Combine

/// Handles angular motion for the roulette wheel.
/// Pure logic: no views, no gestures.
final class WheelPhysics: ObservableObject {

    // MARK: - Tunable parameters (plan ahead)
    /// Exponential friction applied per second (0.0–1.0). Lower = stops faster.
    let frictionPerSecond: CGFloat

    /// Below this angular velocity (rad/s), the wheel snaps to rest.
    let minStopVelocity: CGFloat

    /// Minimum angular velocity (rad/s) required to trigger inertia after drag ends.
    let minSpinVelocity: CGFloat

    /// Hard clamp to avoid insane flicks.
    let maxVelocity: CGFloat

    // MARK: - Published state
    /// Current rotation in radians.
    @Published var rotation: CGFloat = 0

    /// Current angular velocity in rad/s.
    @Published private(set) var angularVelocity: CGFloat = 0

    /// Whether inertia is currently running.
    @Published private(set) var isSpinning: Bool = false

    /// Whether the user is currently dragging/rotating the wheel.
    @Published private(set) var isDragging: Bool = false

    // MARK: - Internals
    private var timer: Timer?
    private let tick: TimeInterval = 1.0 / 60.0

    // MARK: - Init
    init(
        frictionPerSecond: CGFloat = 0.5,
        minStopVelocity: CGFloat = 0.05,
        minSpinVelocity: CGFloat = 10.00,
        maxVelocity: CGFloat = 100.0
    ) {
        self.frictionPerSecond = frictionPerSecond
        self.minStopVelocity = minStopVelocity
        self.minSpinVelocity = minSpinVelocity
        self.maxVelocity = maxVelocity
    }

    deinit {
        stop()
    }

    // MARK: - Control

    /// Call when the user first touches the wheel.
    func beginDrag() {
        stopTimerIfNeeded()
        isDragging = true
        isSpinning = false
    }

    /// Call while dragging to directly rotate the wheel.
    func applyDrag(deltaAngle: CGFloat, velocityEstimate: CGFloat) {
        stopTimerIfNeeded()

        isDragging = true
        isSpinning = false

        rotation += deltaAngle
        angularVelocity = clamp(velocityEstimate)
    }

    /// Call when the drag ends to continue with inertia.
    func endDrag() {
        isDragging = false
        startInertia()
    }

    /// Immediately stop all motion.
    func stop() {
        timer?.invalidate()
        timer = nil
        angularVelocity = 0
        isDragging = false
        isSpinning = false
    }

    // MARK: - Inertia loop
    private func startInertia() {
        stopTimerIfNeeded()

        // If the user barely moved, don’t animate.
        guard abs(angularVelocity) >= minSpinVelocity else {
            isSpinning = false
            angularVelocity = 0
            return
        }

        isSpinning = true

        timer = Timer.scheduledTimer(withTimeInterval: tick, repeats: true) { [weak self] _ in
            guard let self else { return }

            let dt = CGFloat(self.tick)
            self.rotation += self.angularVelocity * dt

            // Apply exponential friction
            let friction = pow(self.frictionPerSecond, dt)
            self.angularVelocity *= friction

            if abs(self.angularVelocity) < self.minStopVelocity {
                self.stop()
            }
        }
    }

    private func stopTimerIfNeeded() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Helpers
    private func clamp(_ v: CGFloat) -> CGFloat {
        min(max(v, -maxVelocity), maxVelocity)
    }
}
