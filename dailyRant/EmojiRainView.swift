import SwiftUI

// MARK: - Tweakables (edit these)

/// Particle spawn rate (emojis per second)
private let particlesPerSecond: Double = 50

/// Falling speed in points per second
private let fallSpeedPtsPerSecond: Double = 350

/// Horizontal bleed beyond the screen (points). Emojis can start outside screen bounds.
private let horizontalBleedPts: CGFloat = 0

/// Random emoji size (font size)
private let minEmojiSize: CGFloat = 12
private let maxEmojiSize: CGFloat = 48

/// Random starting opacity per emoji
private let minStartOpacity: Double = 0.3
private let maxStartOpacity: Double = 1.0

/// Emoji spin (degrees per second)
private let minSpinSpeedDegPerSec: Double = 24
private let maxSpinSpeedDegPerSec: Double = 80

/// Fade behavior (applies to opacity and scale)
private let fadeStartsAfter: Double = 0.25          // seconds after spawn
private let fadeDuration: Double = 1.5             // seconds
private let endOpacity: Double = 0.0              // opacity at end of fade
private let endScale: CGFloat = 0.5               // scale at end of fade

/// Extra vertical padding so particles can spawn above the top and be removed after leaving bottom
private let spawnAboveTopPadding: CGFloat = 40
private let removeBelowBottomPadding: CGFloat = 40

// MARK: - Emoji rain view

struct EmojiRainView: View {
    /// Provide *exactly two* emojis. Rain picks either at random.
    var emojiA: String = "🤬"
    var emojiB: String = "😡"

    /// When false: stops spawning new particles; existing ones keep falling until they leave the screen.
    var isActive: Bool

    @State private var particles: [Particle] = []

    // Timeline-driven spawning (stable in previews + on device)
    @State private var lastTick: Date? = nil
    @State private var spawnAccumulator: Double = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let now = timeline.date

                ZStack {
                    ForEach(particles) { p in
                        let t = now.timeIntervalSince(p.bornAt)
                        let y = CGFloat(t * fallSpeedPtsPerSecond) + p.startYOffset
                        let fade = fadeProgress(elapsed: t)
                        let opacityNow = lerp(p.startOpacity, endOpacity, fade)
                        let scaleNow = lerp(1.0, Double(endScale), fade)
                        let rotationDeg = p.startRotationDeg + (t * p.spinSpeedDegPerSec)

                        Text(p.emoji)
                            .font(.system(size: p.size, weight: .heavy, design: .default))
                            .opacity(opacityNow)
                            .scaleEffect(CGFloat(scaleNow))
                            .rotationEffect(.degrees(rotationDeg))
                            .position(x: p.x, y: y)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: now) { _, _ in
                    tick(now: now, width: w, height: h)
                }
            }
            .onAppear {
                // Do not seed particles; rain must stay fully stopped until isActive == true.
                lastTick = Date()
            }
        }
    }
}

// MARK: - Particle model

private struct Particle: Identifiable {
    let id = UUID()
    let emoji: String
    let x: CGFloat
    let size: CGFloat
    let startOpacity: Double
    let bornAt: Date

    /// We spawn above the top. Y position is computed as (t * speed + startYOffset).
    let startYOffset: CGFloat

    let spinSpeedDegPerSec: Double   // signed (+ / -)
    let startRotationDeg: Double
}

// MARK: - Helpers

private extension EmojiRainView {
    func tick(now: Date, width: CGFloat, height: CGFloat) {
        // Spawn based on elapsed time so we get consistent rain.
        if let last = lastTick {
            let dt = max(0, now.timeIntervalSince(last))

            if isActive {
                spawnAccumulator += dt * particlesPerSecond
                let toSpawn = Int(spawnAccumulator)
                if toSpawn > 0 {
                    for _ in 0..<toSpawn { spawn(width: width) }
                    spawnAccumulator -= Double(toSpawn)
                }
            }
        }

        lastTick = now
        prune(now: now, height: height)
    }

    func spawn(width: CGFloat) {
        let pickA = Bool.random()
        let emoji = pickA ? emojiA : emojiB

        let size = CGFloat.random(in: minEmojiSize...maxEmojiSize)
        let startOpacity = Double.random(in: minStartOpacity...maxStartOpacity)

        let x = CGFloat.random(in: (-horizontalBleedPts)...(width + horizontalBleedPts))
        let startYOffset = -spawnAboveTopPadding - CGFloat.random(in: 0...(maxEmojiSize * 1.2))

        let spinMagnitude = Double.random(in: minSpinSpeedDegPerSec...maxSpinSpeedDegPerSec)
        let spinDirection: Double = Bool.random() ? 1 : -1
        let spinSpeed = spinMagnitude * spinDirection
        let startRotation = Double.random(in: 0...360)

        particles.append(
            Particle(
                emoji: emoji,
                x: x,
                size: size,
                startOpacity: startOpacity,
                bornAt: Date(),
                startYOffset: startYOffset,
                spinSpeedDegPerSec: spinSpeed,
                startRotationDeg: startRotation
            )
        )
    }

    func prune(now: Date, height: CGFloat) {
        // Remove particles that have left the screen by a safe margin.
        particles.removeAll { p in
            let t = now.timeIntervalSince(p.bornAt)
            let y = CGFloat(t * fallSpeedPtsPerSecond) + p.startYOffset
            return y > height + removeBelowBottomPadding
        }

        // Safety cap so we don't blow up memory if someone sets a huge spawn rate.
        if particles.count > 600 {
            particles.removeFirst(particles.count - 600)
        }
    }

    func fadeProgress(elapsed t: Double) -> Double {
        guard fadeDuration > 0 else { return 1 }
        if t <= fadeStartsAfter { return 0 }
        return clamp01((t - fadeStartsAfter) / fadeDuration)
    }
}

private func clamp01(_ x: Double) -> Double {
    min(1, max(0, x))
}

private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * clamp01(t)
}

// MARK: - Preview

#Preview {
    EmojiRainPreviewHost()
}

private struct EmojiRainPreviewHost: View {
    @State private var isRaining = true

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            EmojiRainView(emojiA: "🤬", emojiB: "😡", isActive: isRaining)
                .ignoresSafeArea()

            VStack {
                Spacer()
                Button(isRaining ? "Stop rain" : "Start rain") {
                    isRaining.toggle()
                }
                .buttonStyle(.borderedProminent)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 16)
        }
    }
}
