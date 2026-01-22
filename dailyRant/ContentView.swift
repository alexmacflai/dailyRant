//
//  ContentView.swift
//  dailyRant
//
//  Created by Alex Cruz on 05/01/2026.
//


import SwiftUI
import UIKit

struct ContentView: View {
    // MARK: - Temporary hardcoded “things to be angry about myself”
    private let rantA = "Taxes"
    private let rantB = "Immigrants"
    private let rantC = "Leftists"
    private let rantD = "Sinners"
    private let rantE = "Minorities"

    private var segments: [RouletteWheelView.Segment] {
        let a = RouletteWheelView.Segment(title: rantA, kind: .rant)
        let b = RouletteWheelView.Segment(title: rantB, kind: .rant)
        let c = RouletteWheelView.Segment(title: rantC, kind: .rant)
        let d = RouletteWheelView.Segment(title: rantD, kind: .rant)
        let e = RouletteWheelView.Segment(title: rantE, kind: .rant)
        let none = RouletteWheelView.Segment(title: "No rant", kind: .none)

        var result: [RouletteWheelView.Segment] = []
        result.reserveCapacity(16)

        // abcdeabcdeabcdex
        for _ in 0..<3 {
            result.append(a)
            result.append(b)
            result.append(c)
            result.append(d)
            result.append(e)
        }

        result.append(none)
        return result
    }

    // MARK: - Physics
    @StateObject private var physics = WheelPhysics()

    // MARK: - UI State
    @State private var selectedIndex: Int? = nil
    @State private var tickIndex: Int? = nil
    @State private var hasCompletedSpin: Bool = false
    @State private var wasSpinning: Bool = false

    // Reset transition + UI fading
    @State private var isResetting: Bool = false
    @State private var showAnnouncement: Bool = false
    @State private var announcementOpacity: CGFloat = 0
    @State private var chromeOpacity: CGFloat = 1
    @State private var selectionHighlightOpacity: CGFloat = 0
    @State private var isRainingEmojis: Bool = false

    // Wheel transition (spin -> zoom & drop)
    @State private var wheelScale: CGFloat = 1.0
    @State private var wheelOffsetY: CGFloat = 0.0

    // Hub visuals (controlled here and passed to RouletteWheelView)
    @State private var hubColor: UIColor = .systemOrange
    @State private var angryScale: CGFloat = 1
    @State private var happyScale: CGFloat = 0

    // Gesture sampling
    @State private var lastDragAngle: CGFloat? = nil
    @State private var lastSampleTime: TimeInterval? = nil
    @State private var dragBeganInsideWheel: Bool = false

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            
            // Wheel size
            GeometryReader { proxy in
                let size = min(proxy.size.width, proxy.size.height) * 0.9
                let targetWheelOffsetY = proxy.size.height / 2
                let isWheelInteractionEnabled = !(physics.isSpinning || hasCompletedSpin || isResetting)

                ZStack {
                    // Emoji rain overlay (starts when spin finishes)
                    EmojiRainView(isActive: isRainingEmojis)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                    // Wheel stays centered, regardless of the announcement
                    VStack {
                        Spacer()

                        RouletteWheelView(
                            segments: segments,
                            rotation: physics.rotation,
                            selectedIndex: selectedIndex,
                            tickIndex: tickIndex,
                            selectionHighlightOpacity: selectionHighlightOpacity,
                            hubColor: hubColor,
                            angryScale: angryScale,
                            happyScale: happyScale
                        )
                        .frame(width: size, height: size)
                        .contentShape(Rectangle())
                        .allowsHitTesting(isWheelInteractionEnabled)
                        .gesture(spinGesture(wheelSize: size))
                        .scaleEffect(wheelScale, anchor: .center)
                        .offset(y: wheelOffsetY)

                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                    // Announcement overlays at the top and does not affect wheel layout
                    if showAnnouncement, let selectedIndex {
                        VStack(spacing: 8) {
                            Text(segments[selectedIndex].title)
                                .font(.title2.weight(.semibold))
                                .multilineTextAlignment(.center)

                            Text("Subtitle")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            Text("Angrier than usual today?")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Button {
                                runResetTransition()
                            } label: {
                                Text("Spin again")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(14)
                        .frame(maxWidth: 360)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(.top, 12)
                        .padding(.horizontal, 16)
                        .opacity(announcementOpacity)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .allowsHitTesting(announcementOpacity > 0.01)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
                .onReceive(physics.$isSpinning) { spinning in
                    if spinning {
                        if wasSpinning == false {
                            startWheelTransition(targetOffsetY: targetWheelOffsetY)
                            // Fade out chrome quickly when spin begins.
                            withAnimation(.linear(duration: 0.10)) {
                                chromeOpacity = 0
                            }
                            // Show selection highlight while spinning.
                            withAnimation(.linear(duration: 0.10)) {
                                selectionHighlightOpacity = 1
                            }
                        }
                        wasSpinning = true
                    } else {
                        if wasSpinning {
                            hasCompletedSpin = true
                            selectedIndex = selectedSegmentIndex(rotation: physics.rotation, segmentCount: segments.count)
                            tickIndex = tickIndexFor(rotation: physics.rotation, segmentCount: segments.count)
                            wasSpinning = false
                            isRainingEmojis = true
                            // Only do the hub (color + emoji) celebration when "No rant" wins.
                            if let idx = selectedIndex, segments[idx].kind == .none {
                                runHubTransition()
                            } else {
                                // Default hub state for normal rant results.
                                withAnimation(.none) {
                                    hubColor = .systemOrange
                                    angryScale = 1
                                    happyScale = 0
                                }
                            }
                            // Show announcement and ensure it's fully visible.
                            showAnnouncement = true
                            announcementOpacity = 1
                            // Keep chrome hidden after spin.
                            chromeOpacity = 0
                        }
                    }
                }
                .onReceive(physics.$rotation) { _ in
                    // Keep selectedIndex + tickIndex in sync while dragging or spinning.
                    selectedIndex = selectedSegmentIndex(rotation: physics.rotation, segmentCount: segments.count)
                    tickIndex = tickIndexFor(rotation: physics.rotation, segmentCount: segments.count)
                }
                .onAppear {
                    selectedIndex = selectedSegmentIndex(rotation: physics.rotation, segmentCount: segments.count)
                    tickIndex = tickIndexFor(rotation: physics.rotation, segmentCount: segments.count)
                }
            }
            
            // Top overlay: two icon buttons (fade via chromeOpacity)
            HStack {
                Button {
                    // TODO: handle info action
                } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    // TODO: handle edit action
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.title3)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .frame(maxWidth: .infinity)
            .frame(maxHeight: .infinity, alignment: .top)
            .opacity(chromeOpacity)
            .allowsHitTesting(chromeOpacity > 0.01 && !(physics.isSpinning || hasCompletedSpin || isResetting))

            // Bottom overlay: prompt text (fade via chromeOpacity)
            VStack(spacing: 8) {
                Text("Spin the wheel to be angry")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
            .background(Color.clear)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(edges: .bottom)
            .opacity(chromeOpacity)
            .allowsHitTesting(false)
        }
        .onDisappear {
            physics.stop()
        }
    }

    // MARK: - Gesture
    private func spinGesture(wheelSize: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard physics.isSpinning == false, hasCompletedSpin == false else { return }

                let center = CGPoint(x: wheelSize / 2, y: wheelSize / 2)
                let radius = wheelSize / 2

                // Only start a spin/drag if the gesture BEGAN on the wheel.
                if lastDragAngle == nil {
                    dragBeganInsideWheel = isPoint(value.startLocation, insideCircleWithCenter: center, radius: radius)
                    if dragBeganInsideWheel == false { return }
                    lastSampleAngleReset(at: value.time.timeIntervalSinceReferenceDate)
                }

                guard dragBeganInsideWheel else { return }

                // Clamp the finger to the wheel edge so angle math stays stable outside the wheel.
                let clamped = clamp(value.location, toCircleWithCenter: center, radius: radius)
                let angle = angleFrom(center: center, point: clamped)

                if let last = lastDragAngle {
                    let delta = shortestAngleDelta(from: last, to: angle)

                    // Velocity estimate from delta/time
                    let t1 = value.time.timeIntervalSinceReferenceDate
                    let velocity: CGFloat
                    if let t0 = lastSampleTime {
                        let dt = max(0.001, CGFloat(t1 - t0))
                        velocity = delta / dt
                    } else {
                        velocity = 0
                    }

                    physics.applyDrag(deltaAngle: delta, velocityEstimate: velocity)
                    lastSampleTime = t1
                }

                lastDragAngle = angle
            }
            .onEnded { _ in
                guard physics.isSpinning == false, hasCompletedSpin == false else {
                    dragBeganInsideWheel = false
                    lastDragAngle = nil
                    lastSampleTime = nil
                    return
                }

                if dragBeganInsideWheel {
                    physics.endDrag()
                }

                dragBeganInsideWheel = false
                lastDragAngle = nil
                lastSampleTime = nil
            }
    }

    private func lastSampleAngleReset(at time: TimeInterval) {
        lastSampleTime = time
    }

    // MARK: - Selection
    private func selectedSegmentIndex(rotation: CGFloat, segmentCount: Int) -> Int {
        let slice = (2 * .pi) / CGFloat(segmentCount)
        let pointerAngle = normalizedAngle(-rotation) // pointer “sees” opposite rotation
        return Int(floor(pointerAngle / slice)) % segmentCount
    }

    private func tickIndexFor(rotation: CGFloat, segmentCount: Int) -> Int {
        // 2x frequency: edge + middle for each segment.
        let tickCount = max(1, segmentCount * 2)
        let slice = (2 * .pi) / CGFloat(tickCount)
        let pointerAngle = normalizedAngle(-rotation)
        return Int(floor(pointerAngle / slice)) % tickCount
    }

    // MARK: - Angle helpers
    private func angleFrom(center: CGPoint, point: CGPoint) -> CGFloat {
        let dx = point.x - center.x
        let dy = point.y - center.y

        // atan2 angle is 0 at +x; we want 0 at top, increasing clockwise.
        let raw = atan2(dy, dx)
        let topZero = raw + (.pi / 2)
        return normalizedAngle(topZero)
    }

    private func normalizedAngle(_ a: CGFloat) -> CGFloat {
        var x = a.truncatingRemainder(dividingBy: 2 * .pi)
        if x < 0 { x += 2 * .pi }
        return x
    }

    private func shortestAngleDelta(from: CGFloat, to: CGFloat) -> CGFloat {
        var delta = to - from
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        return delta
    }

    private func resetSpinInstant() {
        physics.stop()
        isRainingEmojis = false

        // Keep current rotation for continuity.
        // Do NOT set physics.rotation = 0.

        wheelScale = 1.0
        wheelOffsetY = 0.0

        hubColor = .systemOrange
        angryScale = 1
        happyScale = 0

        selectedIndex = nil
        tickIndex = tickIndexFor(rotation: physics.rotation, segmentCount: segments.count)

        hasCompletedSpin = false
        wasSpinning = false

        showAnnouncement = false
        announcementOpacity = 0

        chromeOpacity = 1
        selectionHighlightOpacity = 0

        lastDragAngle = nil
        lastSampleTime = nil
        dragBeganInsideWheel = false
    }

    private func runResetTransition() {
        guard isResetting == false else { return }
        isRainingEmojis = false
        isResetting = true

        // Stop physics, but keep the current wheel rotation.
        physics.stop()

        // 0–200ms: fade out announcement.
        withAnimation(.linear(duration: 0.20)) {
            announcementOpacity = 0
        }

        // 0–150ms: fade out selection highlight quickly.
        withAnimation(.linear(duration: 0.15)) {
            selectionHighlightOpacity = 0
        }

        // 0–2s: spring wheel back to center + scale.
        withAnimation(.spring(response: 1.00, dampingFraction: 0.8).speed(1.50)) {
            // speed(0.30) stretches the spring to roughly ~2s total feel.
            wheelScale = 1.0
            wheelOffsetY = 0.0
        }

        // ~200–300ms: show chrome right after announcement fade-out.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) {
            showAnnouncement = false
            withAnimation(.linear(duration: 0.10)) {
                chromeOpacity = 1
            }
        }

        // ~1s: reset hub visuals quickly in the middle of the wheel transition.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.00) {
            withAnimation(.linear(duration: 0.20)) {
                hubColor = .systemOrange
            }
            withAnimation(.easeOut(duration: 0.20)) {
                angryScale = 1
                happyScale = 0
            }
        }

        // ~1s: unlock interactions early (wheel + buttons)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.00) {
            isResetting = false
        }

        // ~2s: finish reset bookkeeping
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.00) {
            hasCompletedSpin = false
            wasSpinning = false

            // Keep continuity: leave rotation as-is.
            selectedIndex = nil
            tickIndex = tickIndexFor(rotation: physics.rotation, segmentCount: segments.count)

            lastDragAngle = nil
            lastSampleTime = nil
            dragBeganInsideWheel = false
        }
    }

    private func startWheelTransition(targetOffsetY: CGFloat) {
        // Ends softly before the wheel typically stops.
        withAnimation(.easeInOut(duration: 6)) {
            wheelScale = 2.25
            wheelOffsetY = targetOffsetY - 25
        }
    }

    private func runHubTransition() {
        // Reset to starting state without animation so repeated triggers are deterministic.
        withAnimation(.none) {
            angryScale = 1
            happyScale = 0
            hubColor = .systemOrange
        }

        // 0–100ms: “🤬” scale 1 → 0 (easeOut)
        withAnimation(.easeIn(duration: 0.05)) {
            angryScale = 0
        }

        // 75–125ms: hub color systemOrange → systemGreen (linear)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0) {
            withAnimation(.linear(duration: 0.2)) {
                hubColor = .systemGreen
            }
        }

        // 100–200ms: “🤗” scale 0 → 1 (easeIn)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.spring(response: 0.2, dampingFraction: 0.4)) {
                happyScale = 1
            }
        }
    }
    private func isPoint(_ p: CGPoint, insideCircleWithCenter c: CGPoint, radius: CGFloat) -> Bool {
        let dx = p.x - c.x
        let dy = p.y - c.y
        return (dx * dx + dy * dy) <= (radius * radius)
    }

    private func clamp(_ p: CGPoint, toCircleWithCenter c: CGPoint, radius: CGFloat) -> CGPoint {
        let dx = p.x - c.x
        let dy = p.y - c.y
        let d2 = dx * dx + dy * dy
        let r2 = radius * radius
        if d2 <= r2 { return p }

        let d = max(0.0001, sqrt(d2))
        let ux = dx / d
        let uy = dy / d
        return CGPoint(x: c.x + ux * radius, y: c.y + uy * radius)
    }
}

#Preview {
    ContentView()
}
