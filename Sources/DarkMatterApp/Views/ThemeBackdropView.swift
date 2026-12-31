import SwiftUI

/// Decorative, non-interactive backdrop that gives each signature theme its own atmosphere
/// while staying subtle enough to keep text readable.
struct ThemeBackdropView: View {
    let kind: ThemeBackdrop
    let tint: Color
    let opacity: Double

    var body: some View {
        if kind == .none || opacity <= 0.001 {
            EmptyView()
        } else {
            Canvas { context, size in
                guard size.width > 1, size.height > 1 else { return }
                switch kind {
                case .none:
                    break
                case .stars:
                    drawStars(&context, size: size)
                case .waves:
                    drawWaves(&context, size: size)
                case .flames:
                    drawFlames(&context, size: size)
                case .portal:
                    drawPortal(&context, size: size)
                case .sakura:
                    drawSakura(&context, size: size)
                case .gotham:
                    drawGotham(&context, size: size)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func random(_ index: Int, _ salt: Double = 0) -> Double {
        let value = sin(Double(index) * 12.9898 + salt * 78.233) * 43758.5453
        return value - floor(value)
    }

    private func scaled(_ index: Int, opacity factor: Double) -> Color {
        tint.opacity(min(1, opacity * factor))
    }

    // MARK: - Stars

    private func drawStars(_ context: inout GraphicsContext, size: CGSize) {
        let scale = max(0.65, min(1.35, min(size.width, size.height) / 620))
        for index in 0..<44 {
            let x = random(index, 1) * size.width
            let y = random(index, 2) * size.height
            let radius = (0.7 + random(index, 3) * 1.7) * scale
            let strength = 0.25 + random(index, 4) * 0.7
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(scaled(index, opacity: strength)))
            if index % 9 == 0 {
                var sparkle = Path()
                let arm = radius * 3
                sparkle.move(to: CGPoint(x: x - arm, y: y))
                sparkle.addLine(to: CGPoint(x: x + arm, y: y))
                sparkle.move(to: CGPoint(x: x, y: y - arm))
                sparkle.addLine(to: CGPoint(x: x, y: y + arm))
                context.stroke(sparkle, with: .color(scaled(index, opacity: strength * 0.8)), lineWidth: 0.7 * scale)
            }
        }
    }

    // MARK: - Waves

    private func drawWaves(_ context: inout GraphicsContext, size: CGSize) {
        let scale = max(0.6, min(1.3, size.height / 640))
        for line in 0..<4 {
            let baseY = size.height * (0.58 + Double(line) * 0.11)
            let amplitude = size.height * (0.022 + Double(line % 2) * 0.012)
            let phase = Double(line) * 1.7
            var path = Path()
            var x: CGFloat = -20
            var first = true
            while x <= size.width + 20 {
                let t = Double(x / max(size.width, 1)) * .pi * 2.4 + phase
                let y = baseY + sin(t) * amplitude + sin(t * 2.1 + 0.8) * amplitude * 0.35
                let point = CGPoint(x: x, y: y)
                if first {
                    path.move(to: point)
                    first = false
                } else {
                    path.addLine(to: point)
                }
                x += 12
            }
            context.stroke(
                path,
                with: .color(scaled(line, opacity: 0.52 - Double(line) * 0.08)),
                style: StrokeStyle(lineWidth: (1.1 + Double(line % 2) * 0.5) * scale, lineCap: .round)
            )
        }

        // A soft horizon glow.
        let glow = CGRect(x: -size.width * 0.1, y: size.height * 0.74, width: size.width * 1.2, height: size.height * 0.4)
        context.fill(
            Path(ellipseIn: glow),
            with: .color(scaled(0, opacity: 0.14))
        )
    }

    // MARK: - Flames

    private func drawFlames(_ context: inout GraphicsContext, size: CGSize) {
        let scale = max(0.6, min(1.3, size.height / 620))
        let count = 9
        for index in 0..<count {
            let x = size.width * (0.06 + Double(index) / Double(count - 1) * 0.88)
            let height = size.height * (0.12 + random(index, 5) * 0.13)
            let width = height * 0.46
            let baseY = size.height + height * 0.12
            var flame = Path()
            flame.move(to: CGPoint(x: x - width * 0.5, y: baseY))
            flame.addCurve(
                to: CGPoint(x: x, y: baseY - height),
                control1: CGPoint(x: x - width * 0.55, y: baseY - height * 0.45),
                control2: CGPoint(x: x - width * 0.12, y: baseY - height * 0.72)
            )
            flame.addCurve(
                to: CGPoint(x: x + width * 0.5, y: baseY),
                control1: CGPoint(x: x + width * 0.18, y: baseY - height * 0.66),
                control2: CGPoint(x: x + width * 0.55, y: baseY - height * 0.34)
            )
            flame.closeSubpath()
            context.fill(flame, with: .color(scaled(index, opacity: 0.28 + random(index, 6) * 0.28)))

            let inner = flame.applying(CGAffineTransform(translationX: x, y: baseY).scaledBy(x: 0.45, y: 0.6).translatedBy(x: -x, y: -baseY))
            context.fill(inner, with: .color(scaled(index, opacity: 0.20)))

            // Ember.
            let ember = CGRect(
                x: x + (random(index, 7) - 0.5) * width * 2,
                y: baseY - height * (1.2 + random(index, 8) * 0.6),
                width: 3 * scale,
                height: 3 * scale
            )
            context.fill(Path(ellipseIn: ember), with: .color(scaled(index, opacity: 0.42)))
        }
    }

    // MARK: - Portal

    private func drawPortal(_ context: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width * 0.79, y: size.height * 0.26)
        let unit = min(size.width, size.height) * 0.4
        for ring in 0..<5 {
            let radius = unit * (0.34 + Double(ring) * 0.24)
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(scaled(ring, opacity: 0.42 - Double(ring) * 0.065)),
                style: StrokeStyle(lineWidth: (1.4 - Double(ring) * 0.15), dash: ring % 2 == 0 ? [] : [5, 9])
            )
        }

        // Diagonal gate rays.
        for index in 0..<7 {
            let angle = Double(index) * (.pi * 2 / 7) + 0.4
            let inner = unit * 0.5
            let outer = unit * 1.22
            var ray = Path()
            ray.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            ray.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            context.stroke(ray, with: .color(scaled(index, opacity: 0.28)), lineWidth: 1.2)
        }

        let core = CGRect(x: center.x - unit * 0.11, y: center.y - unit * 0.11, width: unit * 0.22, height: unit * 0.22)
        context.fill(Path(ellipseIn: core), with: .color(scaled(0, opacity: 0.55)))

        // Drifting motes.
        for index in 0..<12 {
            let x = random(index, 11) * size.width
            let y = random(index, 12) * size.height
            let side = 2 + random(index, 13) * 2.5
            let rect = CGRect(x: x, y: y, width: side, height: side)
            context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(scaled(index, opacity: 0.35)))
        }
    }

    // MARK: - Sakura

    private func drawSakura(_ context: inout GraphicsContext, size: CGSize) {
        let scale = max(0.65, min(1.3, min(size.width, size.height) / 640))
        let blossoms = 8
        for index in 0..<blossoms {
            let x = size.width * (0.08 + random(index, 21) * 0.84)
            let y = size.height * (0.12 + random(index, 22) * 0.76)
            let radius = (7 + random(index, 23) * 9) * scale
            let rotation = random(index, 24) * .pi * 2
            drawBlossom(&context, center: CGPoint(x: x, y: y), radius: radius, rotation: rotation, strength: 0.5)
        }

        for index in 0..<16 {
            let x = size.width * random(index, 31)
            let y = size.height * random(index, 32)
            let angle = random(index, 33) * .pi
            let length = (4 + random(index, 34) * 5) * scale
            let width = length * 0.42
            var petal = Path(ellipseIn: CGRect(x: -length, y: -width / 2, width: length * 2, height: width))
            let transform = CGAffineTransform(translationX: x, y: y).rotated(by: angle)
            petal = petal.applying(transform)
            context.fill(petal, with: .color(scaled(index, opacity: 0.38 + random(index, 35) * 0.25)))
        }
    }

    private func drawBlossom(_ context: inout GraphicsContext, center: CGPoint, radius: CGFloat, rotation: Double, strength: Double) {
        for petal in 0..<5 {
            let angle = rotation + Double(petal) * (.pi * 2 / 5)
            let distance = radius * 0.56
            let cx = center.x + CGFloat(cos(angle)) * distance
            let cy = center.y + CGFloat(sin(angle)) * distance
            var path = Path(ellipseIn: CGRect(x: -radius * 0.55, y: -radius * 0.34, width: radius * 1.1, height: radius * 0.68))
            path = path.applying(CGAffineTransform(translationX: cx, y: cy).rotated(by: angle))
            context.fill(path, with: .color(scaled(petal, opacity: strength)))
        }
        let coreRect = CGRect(x: center.x - radius * 0.2, y: center.y - radius * 0.2, width: radius * 0.4, height: radius * 0.4)
        context.fill(Path(ellipseIn: coreRect), with: .color(scaled(0, opacity: strength * 1.25)))
    }

    // MARK: - Gotham

    private func drawGotham(_ context: inout GraphicsContext, size: CGSize) {
        let scale = max(0.6, min(1.3, size.height / 640))

        // Bat-signal beam and glow.
        let signalCenter = CGPoint(x: size.width * 0.76, y: size.height * 0.22)
        let signalRadius = min(size.width, size.height) * 0.085
        let beam = Path { path in
            path.move(to: CGPoint(x: signalCenter.x - signalRadius * 0.8, y: signalCenter.y + signalRadius * 0.3))
            path.addLine(to: CGPoint(x: signalCenter.x - signalRadius * 8, y: size.height * 0.92))
            path.addLine(to: CGPoint(x: signalCenter.x + signalRadius * 3, y: size.height * 0.96))
            path.addLine(to: CGPoint(x: signalCenter.x + signalRadius * 0.8, y: signalCenter.y + signalRadius * 0.3))
            path.closeSubpath()
        }
        context.fill(
            beam,
            with: .linearGradient(
                Gradient(colors: [scaled(0, opacity: 0.38), scaled(0, opacity: 0.02)]),
                startPoint: signalCenter,
                endPoint: CGPoint(x: signalCenter.x - signalRadius * 6, y: size.height)
            )
        )

        let halo = CGRect(
            x: signalCenter.x - signalRadius * 1.7,
            y: signalCenter.y - signalRadius * 1.7,
            width: signalRadius * 3.4,
            height: signalRadius * 3.4
        )
        context.fill(Path(ellipseIn: halo), with: .color(scaled(0, opacity: 0.16)))

        let disc = CGRect(
            x: signalCenter.x - signalRadius,
            y: signalCenter.y - signalRadius,
            width: signalRadius * 2,
            height: signalRadius * 2
        )
        context.fill(Path(ellipseIn: disc), with: .color(scaled(0, opacity: 0.55)))

        // Bat silhouette.
        let s = signalRadius
        var bat = Path()
        bat.move(to: CGPoint(x: signalCenter.x, y: signalCenter.y - s * 0.26))
        bat.addCurve(
            to: CGPoint(x: signalCenter.x + s * 0.82, y: signalCenter.y - s * 0.22),
            control1: CGPoint(x: signalCenter.x + s * 0.18, y: signalCenter.y - s * 0.74),
            control2: CGPoint(x: signalCenter.x + s * 0.52, y: signalCenter.y - s * 0.62)
        )
        bat.addCurve(
            to: CGPoint(x: signalCenter.x + s * 0.42, y: signalCenter.y + s * 0.4),
            control1: CGPoint(x: signalCenter.x + s * 0.74, y: signalCenter.y + s * 0.02),
            control2: CGPoint(x: signalCenter.x + s * 0.66, y: signalCenter.y + s * 0.34)
        )
        bat.addCurve(
            to: CGPoint(x: signalCenter.x, y: signalCenter.y + s * 0.32),
            control1: CGPoint(x: signalCenter.x + s * 0.26, y: signalCenter.y + s * 0.5),
            control2: CGPoint(x: signalCenter.x + s * 0.12, y: signalCenter.y + s * 0.26)
        )
        bat.addCurve(
            to: CGPoint(x: signalCenter.x - s * 0.42, y: signalCenter.y + s * 0.4),
            control1: CGPoint(x: signalCenter.x - s * 0.12, y: signalCenter.y + s * 0.26),
            control2: CGPoint(x: signalCenter.x - s * 0.26, y: signalCenter.y + s * 0.5)
        )
        bat.addCurve(
            to: CGPoint(x: signalCenter.x - s * 0.82, y: signalCenter.y - s * 0.22),
            control1: CGPoint(x: signalCenter.x - s * 0.66, y: signalCenter.y + s * 0.34),
            control2: CGPoint(x: signalCenter.x - s * 0.74, y: signalCenter.y + s * 0.02)
        )
        bat.addCurve(
            to: CGPoint(x: signalCenter.x, y: signalCenter.y - s * 0.26),
            control1: CGPoint(x: signalCenter.x - s * 0.52, y: signalCenter.y - s * 0.62),
            control2: CGPoint(x: signalCenter.x - s * 0.18, y: signalCenter.y - s * 0.74)
        )
        bat.closeSubpath()
        context.fill(bat, with: .color(scaled(1, opacity: 0.78)))

        // Skyline silhouette along the bottom.
        let buildingCount = 18
        for index in 0..<buildingCount {
            let width = size.width / CGFloat(buildingCount) + 6
            let x = CGFloat(index) * (size.width / CGFloat(buildingCount)) - 3
            let height = size.height * (0.10 + random(index, 41) * 0.22)
            let rect = CGRect(x: x, y: size.height - height, width: width, height: height)
            context.fill(Path(rect), with: .color(scaled(index, opacity: 0.55)))
            if index % 3 == 0 {
                let spire = CGRect(x: x + width * 0.42, y: size.height - height - 12 * scale, width: width * 0.16, height: 12 * scale)
                context.fill(Path(spire), with: .color(scaled(index, opacity: 0.55)))
            }
            // A few lit windows.
            if index % 2 == 0 {
                for row in 0..<3 {
                    let window = CGRect(
                        x: x + width * (0.3 + CGFloat(row % 2) * 0.28),
                        y: size.height - height + 8 * scale + CGFloat(row) * 10 * scale,
                        width: 3 * scale,
                        height: 4 * scale
                    )
                    if random(index, Double(50 + row)) > 0.35 {
                        context.fill(Path(window), with: .color(scaled(index, opacity: 0.5)))
                    }
                }
            }
        }
    }
}

/// Lightweight version used inside the miniature theme preview cards.
struct ThemePreviewBackdrop: View {
    let kind: ThemeBackdrop
    let tint: Color
    let opacity: Double

    var body: some View {
        ThemeBackdropView(kind: kind, tint: tint, opacity: opacity)
    }
}
