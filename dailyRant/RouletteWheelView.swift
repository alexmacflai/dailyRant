import SwiftUI
import UIKit

extension UIColor {
    /// Returns a color with brightness multiplied by the given factor (clamped to 0...1).
    /// If HSB components can't be extracted, returns self.
    func withAdjustedBrightness(_ factor: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        let newB = min(max(b * factor, 0), 1)
        return UIColor(hue: h, saturation: s, brightness: newB, alpha: a)
    }
}

extension UIColor {
    /// Adjusts saturation and/or brightness in HSB space (values are clamped to 0...1).
    /// Pass nil to keep the original component.
    func withAdjustedHSB(brightness: CGFloat? = nil, saturation: CGFloat? = nil) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        let newS = min(max(saturation ?? s, 0), 1)
        let newB = min(max(brightness ?? b, 0), 1)
        return UIColor(hue: h, saturation: newS, brightness: newB, alpha: a)
    }
}

final class SelectionHaptics {
    private let generator = UISelectionFeedbackGenerator()

    init() {
        // Warm it up so the first tick isn't laggy.
        generator.prepare()
    }

    func selectionChanged() {
        generator.selectionChanged()
    }
}

// MARK: - Main wheel view
/// Visual-only roulette wheel.
/// - No physics here. You pass `rotation` in radians.
/// - Pointer is fixed at 12 o’clock.
struct RouletteWheelView: View {
    // MARK: - Types
    struct Segment: Identifiable, Hashable {
        enum Kind: Hashable {
            case rant
            case none
        }

        let id = UUID()
        let title: String
        let kind: Kind
    }

    // MARK: - Inputs
    let segments: [Segment]               // 16 in this project (but supports any count).
    var rotation: CGFloat                 // radians
    var selectedIndex: Int? = nil         // optional highlight
    var tickIndex: Int? = nil             // drives haptics + pointer wiggle (parent sets; use 2x segments)
    var selectionHighlightOpacity: CGFloat = 1 // 0..1, fades selected wedge + selected label styling
    var labelOuterNudge: CGFloat = -5      // positive pushes labels toward the rim

    var hubColor: UIColor = .systemOrange
    var angryScale: CGFloat = 1
    var happyScale: CGFloat = 0

    // MARK: - Feedback
    @State private var haptics = SelectionHaptics()
    @State private var pointerWiggle: CGFloat = 0

    // Cancel/restart wiggle steps when ticks arrive faster than the animation cadence.
    @State private var wiggleStep1: DispatchWorkItem? = nil
    @State private var wiggleStep2: DispatchWorkItem? = nil

    // MARK: - Layout
    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let wheelSize = size * 0.96 // leaves room for the bezel/rims

            ZStack {
                // Slices
                ZStack {
                    ForEach(Array(segments.enumerated()), id: \.offset) { index, seg in
                        let isSelected = (selectedIndex == index)
                        let start = angleForStart(of: index, count: segments.count)
                        let end = angleForStart(of: index + 1, count: segments.count)

                        WheelWedge(startAngle: start, endAngle: end)
                            .fill(fillColor(for: seg, index: index))
                            .overlay {
                                if isSelected {
                                    WheelWedge(startAngle: start, endAngle: end)
                                        .fill(Color(UIColor.systemRed.withAdjustedBrightness(1)))
                                        .opacity(selectionHighlightOpacity)
                                }
                            }
                            .overlay(
                                WheelWedge(startAngle: start, endAngle: end)
                                    .stroke(Color(UIColor.separator), lineWidth: 1)
                            )
                            .overlay {
                                let baseColor = UIColor.systemYellow
                                let darkBaseColor = baseColor.withAdjustedHSB(brightness: 1.0, saturation: 0.3)
                                let lightBaseColor = baseColor.withAdjustedHSB(brightness: 0.85, saturation: 0.9)

                                let defaultLabelColor: UIColor = (seg.kind == .none)
                                    ? UIColor.systemYellow.withAdjustedBrightness(1)
                                    : ((index % 2 == 0) ? darkBaseColor : lightBaseColor)

                                let labelUIColor: UIColor = (isSelected && selectionHighlightOpacity > 0.01)
                                    ? UIColor.white
                                    : defaultLabelColor

                                WedgeLabel(
                                    text: seg.title,
                                    startAngle: start,
                                    endAngle: end,
                                    radius: (wheelSize * 0.5) * 0.88,
                                    outerNudge: labelOuterNudge,
                                    labelColor: labelUIColor,
                                    isSelected: isSelected
                                )
                            }
                    }
                }
                .frame(width: wheelSize, height: wheelSize)
                .rotationEffect(.radians(Double(rotation)))

                // Rim / bezel
                Circle()
                    .stroke(.separator, lineWidth: 1)

                // Spacer ring to visually separate the rims (cuts a gap using the app background color)
                Circle()
                    .inset(by: size * 0.02)
                    .stroke(Color(UIColor.secondarySystemBackground), lineWidth: 14)

                // Inner rim
                Circle()
                    .inset(by: size * 0.04)
                    .stroke(.separator, lineWidth: 1)

                // Decorative rivets / dots (spins with the wheel)
                DotsRing(dotCount: 32)
                    .inset(by: size * 0.02)
                    .fill(.tertiary)
                    .rotationEffect(.radians(Double(rotation)))

                // Center hub / CTA
                Circle()
                    .fill(Color(hubColor))
                    .frame(width: size * 0.3, height: size * 0.3)
                    .overlay(Circle().stroke(Color(UIColor.separator), lineWidth: 1))
                    .overlay {
                        ZStack {
                            Text("🤬") // angry
                                .scaleEffect(angryScale)
                            Text("🤗") // happy
                                .scaleEffect(happyScale)
                        }
                        .font(.system(size: size * 0.15, weight: .regular))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(UIColor.label))
                    }

                // Pointer (fixed at 12 o’clock)
                PointerContainer(wiggleRadians: pointerWiggle)
                    .frame(width: size * 0.05, height: size * 0.08)
                    .offset(y: -(size * 0.5) - (size * 0.02))
            }
            .frame(width: size, height: size)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: tickIndex) { oldValue, newValue in
            guard let newTick = newValue else { return }
            guard newValue != oldValue else { return }

            // 1) Native iOS "dial tick" haptic.
            haptics.selectionChanged()

            // 2) Pointer wiggle (twice as often, like the rim dots clicking).
            let dir = wiggleDirection(from: oldValue, to: newTick, count: segments.count * 2)
            wigglePointer(direction: dir)
        }
    }

    // MARK: - Rendering helpers
    private func fillColor(for seg: Segment, index: Int) -> Color {
        if seg.kind == .none { return Color(UIColor.label) }
        let baseColor = UIColor.systemYellow
        let a = Color(baseColor.withAdjustedHSB(brightness: 0.95, saturation: 1))
        let b = Color(baseColor.withAdjustedHSB(brightness: 2, saturation: 0.5))
        return (index % 2 == 0) ? a : b
    }

    private func angleForStart(of index: Int, count: Int) -> Angle {
        let slice = 2 * Double.pi / Double(count)
        return .radians(Double(index) * slice)
    }

    private func wiggleDirection(from old: Int?, to new: Int, count: Int) -> CGFloat {
        guard let old else { return 1 }
        if count <= 1 { return 1 }

        // Decide direction using modular shortest-step logic.
        let forward = (new - old + count) % count
        let backward = (old - new + count) % count
        return (forward <= backward) ? 1 : -1
    }

    private func wigglePointer(direction: CGFloat) {
        // Cancel any in-flight wiggle steps so a new tick can retrigger d1 immediately.
        wiggleStep1?.cancel()
        wiggleStep2?.cancel()
        wiggleStep1 = nil
        wiggleStep2 = nil

        // Immediate reset (no animation) prevents getting stuck mid-state.
        pointerWiggle = 0

        // Small, quick wiggle. Triggers often, so keep it subtle.
        let d1 = CGFloat(15) * (.pi / 180) * direction
        let d2 = CGFloat(2) * (.pi / 180) * -direction

        // Kick to d1 right away.
        withAnimation(.spring(response: 0.09, dampingFraction: 0.55)) {
            pointerWiggle = d1
        }

        // Then to d2...
        let step1 = DispatchWorkItem {
            withAnimation(.spring(response: 0.10, dampingFraction: 0.60)) {
                pointerWiggle = d2
            }
        }
        wiggleStep1 = step1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: step1)

        // ...then settle back to 0.
        let step2 = DispatchWorkItem {
            withAnimation(.spring(response: 0.12, dampingFraction: 0.70)) {
                pointerWiggle = 0
            }
        }
        wiggleStep2 = step2
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: step2)
    }
}

// MARK: - Slice labels
private struct WedgeLabel: View {
    let text: String
    let startAngle: Angle
    let endAngle: Angle
    let radius: CGFloat
    let outerNudge: CGFloat
    let labelColor: UIColor
    let isSelected: Bool

    var body: some View {
        let mid = (startAngle.radians + endAngle.radians) / 2
        let theta = abs(endAngle.radians - startAngle.radians) // slice angle (radians)

        // We use the same screen-space convention as WheelWedge (which subtracts 90°).
        // Radial direction pointing to the middle of the wedge:
        let radialAngle = mid - Double.pi / 2

        // Text should be parallel/tangent to the rim.
        // At the top (mid ≈ 0), this yields 0° rotation (horizontal).
        let textRotation = mid

        // Textbox sizing BEFORE rotation:
        // - Width is along the tangent (controls wrapping)
        // - Height is the radial depth allowed (text starts at rim and goes inward)
        let arcLen = radius * CGFloat(theta)
        let boxW = max(20, arcLen * 0.6)
        let boxH = radius * 0.6

        // Place the CENTER of the label box along the wedge radial line.
        // The box extends inward by half its height, so the top sits near the rim.
        let centerDistance = radius - (boxH / 3) + outerNudge

        let x = cos(radialAngle) * Double(centerDistance)
        let y = sin(radialAngle) * Double(centerDistance)

        TextKitWrappedLabel(
            text: text.uppercased(),
            color: labelColor
        )
        .frame(width: boxW, height: boxH, alignment: .top) // ALWAYS start from rim side
        .overlay(Rectangle().stroke(
            Color.red,
            lineWidth: 0)) // QA frame
        .rotationEffect(.radians(textRotation))              // tangent to rim (top slice is horizontal)
        .offset(x: x, y: y)
    }
}
private struct TextKitWrappedLabel: UIViewRepresentable {
    let text: String
    let color: UIColor

    final class WrappedUILabel: UILabel {
        // Top-align the text inside the label bounds (UILabel centers vertically by default).
        override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines numberOfLines: Int) -> CGRect {
            var rect = super.textRect(forBounds: bounds, limitedToNumberOfLines: numberOfLines)
            rect.origin.y = bounds.origin.y
            return rect
        }

        override func drawText(in rect: CGRect) {
            let r = textRect(forBounds: rect, limitedToNumberOfLines: numberOfLines)
            super.drawText(in: r)
        }
    }

    final class ContainerView: UIView {
        let label = WrappedUILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear

            label.translatesAutoresizingMaskIntoConstraints = false
            label.backgroundColor = .clear
            label.numberOfLines = 0
            label.textAlignment = .center
            label.lineBreakMode = .byCharWrapping

            // Make wrapping deterministic under tight frames.
            label.setContentCompressionResistancePriority(.required, for: .vertical)
            label.setContentHuggingPriority(.required, for: .vertical)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)

            addSubview(label)

            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: leadingAnchor),
                label.trailingAnchor.constraint(equalTo: trailingAnchor),
                label.topAnchor.constraint(equalTo: topAnchor),
                label.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // Critical: UILabel wraps based on this width.
            label.preferredMaxLayoutWidth = bounds.width
        }
    }

    func makeUIView(context: Context) -> ContainerView {
        ContainerView()
    }

    func updateUIView(_ view: ContainerView, context: Context) {
        // Build a font with black weight and compressed width if available.
        let baseDescriptor = UIFont.systemFont(ofSize: 16, weight: .black).fontDescriptor
        let compressedTraits: [UIFontDescriptor.TraitKey: Any] = [
            .weight: UIFont.Weight.black,
            .width: UIFont.Width.compressed
        ]
        let descriptor = baseDescriptor.addingAttributes([
            UIFontDescriptor.AttributeName.traits: compressedTraits
        ])
        let compactBlackFont = UIFont(descriptor: descriptor, size: 24)

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byCharWrapping
        style.hyphenationFactor = 0.0 // NO hyphenation
        style.lineHeightMultiple = 0.8

        view.label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .font: compactBlackFont,
                .foregroundColor: color,
                .paragraphStyle: style
            ]
        )
    }
}

// MARK: - Shapes
private struct WheelWedge: Shape {
    let startAngle: Angle
    let endAngle: Angle

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2

        let start = startAngle - .degrees(90)
        let end = endAngle - .degrees(90)

        p.move(to: center)
        p.addArc(center: center, radius: r, startAngle: start, endAngle: end, clockwise: false)
        p.closeSubpath()
        return p
    }
}

private struct DotsRing: InsettableShape {
    var insetAmount: CGFloat = 0
    let dotCount: Int

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let radius = (min(rect.width, rect.height) / 2) - insetAmount
        let center = CGPoint(x: rect.midX, y: rect.midY)

        for i in 0..<dotCount {
            let a = (2 * CGFloat.pi) * (CGFloat(i) / CGFloat(dotCount))
            let x = center.x + cos(a) * radius
            let y = center.y + sin(a) * radius
            p.addEllipse(in: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
        }

        return p
    }
}

private struct PointerContainer: View {
    let wiggleRadians: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            // Move the triangle DOWN inside the container so the container's TOP
            // behaves like a pivot near the rim.
            RoundedTriangle(cornerRadius: 3)
                .fill(Color(UIColor.systemRed))
                .overlay(RoundedTriangle(cornerRadius: 3).stroke(Color(UIColor.separator), lineWidth: 1))
                .padding(.top, 4)
        }
        // Rotate the CONTAINER so we can later tune the pivot by moving the triangle inside.
        .rotationEffect(.radians(Double(wiggleRadians)), anchor: .top)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Pointing down (so it “points” into the wheel)
        p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

private struct RoundedTriangle: Shape {
    var cornerRadius: CGFloat = 3
    func path(in rect: CGRect) -> Path {
        // Define the three corners of the triangle (pointing down)
        let p0 = CGPoint(x: rect.midX, y: rect.maxY)   // bottom tip
        let p1 = CGPoint(x: rect.maxX, y: rect.minY)   // top-right
        let p2 = CGPoint(x: rect.minX, y: rect.minY)   // top-left

        // Helper to compute a point along the edge offset by radius
        func offsetPoint(from a: CGPoint, to b: CGPoint, by d: CGFloat) -> CGPoint {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = max(hypot(dx, dy), 0.0001)
            let ux = dx / len
            let uy = dy / len
            return CGPoint(x: a.x + ux * d, y: a.y + uy * d)
        }

        // Clamp radius to avoid overlaps on very small rects
        let r = min(cornerRadius, min(rect.width, rect.height) / 4)

        // Compute the rounded corner points
        let p0_to_p1 = offsetPoint(from: p0, to: p1, by: r)
        let p0_to_p2 = offsetPoint(from: p0, to: p2, by: r)

        let p1_to_p2 = offsetPoint(from: p1, to: p2, by: r)
        let p1_to_p0 = offsetPoint(from: p1, to: p0, by: r)

        let p2_to_p0 = offsetPoint(from: p2, to: p0, by: r)
        let p2_to_p1 = offsetPoint(from: p2, to: p1, by: r)

        var path = Path()
        path.move(to: p0_to_p1)
        path.addLine(to: p1_to_p0)
        path.addQuadCurve(to: p1_to_p2, control: p1)
        path.addLine(to: p2_to_p1)
        path.addQuadCurve(to: p2_to_p0, control: p2)
        path.addLine(to: p0_to_p2)
        path.addQuadCurve(to: p0_to_p1, control: p0)
        path.closeSubpath()
        return path
    }
}

