import SwiftUI

/// Decorative, non-interactive backdrop that gives each theme its own atmosphere while staying
/// subtle enough to keep text readable. Artwork is original vector drawing (Canvas) so it scales
/// cleanly at any resolution, ships with zero third-party asset licensing, and adapts to the
/// active light/dark palette.
struct ThemeBackdropView: View {
    let kind: ThemeBackdrop
    let tint: Color
    let opacity: Double
    let isDark: Bool
    /// Main app surfaces opt in; miniature previews remain still so settings stays cheap.
    var allowsAnimation: Bool = false

    @AppStorage(AppearanceStorage.animateKey) private var animateBackgrounds = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKeys.reduceMotion) private var reduceMotionOverride = false
    @Environment(\.scenePhase) private var scenePhase

    private var isAnimating: Bool {
        allowsAnimation && animateBackgrounds && !(reduceMotion || reduceMotionOverride) && scenePhase == .active
    }

    var body: some View {
        if kind == .none || opacity <= 0.001 {
            EmptyView()
        } else if isAnimating {
            ZStack {
                Canvas(rendersAsynchronously: true) { context, size in
                    guard size.width > 1, size.height > 1 else { return }
                    drawStaticLayer(&context, size: size)
                }
                ThemeMotionView(kind: kind, tint: tint, opacity: opacity, isDark: isDark)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            backdropCanvas(time: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Static artwork drawn once beneath the Core Animation motion layer.
    private func drawStaticLayer(_ context: inout GraphicsContext, size: CGSize) {
        switch kind {
        case .none:
            break
        case .aurora:
            drawAurora(&context, size: size, time: 0, motion: false)
        case .stars:
            drawStars(&context, size: size, time: 0)
        case .waves:
            drawWaves(&context, size: size, time: 0, motion: false)
        case .flames:
            drawFlames(&context, size: size, time: 0, motion: false)
        case .portal:
            drawPortal(&context, size: size, time: 0, motion: false)
        case .sakura:
            drawSakura(&context, size: size, time: 0, motion: false)
        case .gotham:
            drawGotham(&context, size: size, time: 0, motion: false)
        case .matrix:
            drawMatrix(&context, size: size, time: 0, motion: false)
        }
    }

    private func backdropCanvas(time: TimeInterval) -> some View {
        Canvas(rendersAsynchronously: true) { context, size in
            guard size.width > 1, size.height > 1 else { return }
            switch kind {
            case .none:
                break
            case .aurora:
                drawAurora(&context, size: size, time: time)
            case .stars:
                drawStars(&context, size: size, time: time)
            case .waves:
                drawWaves(&context, size: size, time: time)
            case .flames:
                drawFlames(&context, size: size, time: time)
            case .portal:
                drawPortal(&context, size: size, time: time)
            case .sakura:
                drawSakura(&context, size: size, time: time)
            case .gotham:
                drawGotham(&context, size: size, time: time)
            case .matrix:
                drawMatrix(&context, size: size, time: time)
            }
        }
    }

    // MARK: - Helpers

    private func random(_ index: Int, _ salt: Double = 0) -> Double {
        let value = sin(Double(index) * 12.9898 + salt * 78.233) * 43758.5453
        return value - floor(value)
    }

    private func wrap(_ value: Double, _ span: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: span)
        return remainder < 0 ? remainder + span : remainder
    }

    private func scaled(_ index: Int, opacity factor: Double) -> Color {
        tint.opacity(min(1, max(0, opacity * factor)))
    }

    private func point(_ center: CGPoint, angle: Double, radius: Double) -> CGPoint {
        CGPoint(
            x: center.x + CGFloat(cos(angle) * radius),
            y: center.y + CGFloat(sin(angle) * radius)
        )
    }

    // MARK: - Aurora (iMessage / Graphite)

    private func drawAurora(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        if motion {
        let unit = min(size.width, size.height)
        let blobs: [(x: Double, y: Double, r: Double, sx: Double, sy: Double, phase: Double, strength: Double)] = [
            (0.18, 0.22, 0.64, 0.035, 0.028, 0.0, 0.90),
            (0.82, 0.16, 0.56, 0.030, 0.032, 1.9, 0.78),
            (0.58, 0.74, 0.70, 0.026, 0.022, 3.5, 0.62),
            (0.08, 0.88, 0.52, 0.032, 0.025, 5.1, 0.54),
        ]
        for (index, blob) in blobs.enumerated() {
            let cx = size.width * CGFloat(blob.x + blob.sx * sin(time * 0.13 + blob.phase))
            let cy = size.height * CGFloat(blob.y + blob.sy * cos(time * 0.11 + blob.phase * 1.3))
            let radius = unit * CGFloat(blob.r * (1 + 0.04 * sin(time * 0.17 + blob.phase)))
            let rect = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [scaled(index, opacity: blob.strength), scaled(index, opacity: 0)]),
                    center: CGPoint(x: cx, y: cy),
                    startRadius: 0,
                    endRadius: radius
                )
            )
        }
        }

        // Two barely-there diagonal light sheens for a clean, glassy finish.
        for index in 0..<2 {
            let x = size.width * (0.25 + CGFloat(index) * 0.46) + CGFloat(sin(time * 0.07 + Double(index) * 1.7) * 18)
            var sheen = Path()
            sheen.move(to: CGPoint(x: x - size.width * 0.22, y: size.height))
            sheen.addLine(to: CGPoint(x: x + size.width * 0.10, y: 0))
            context.stroke(sheen, with: .color(scaled(index, opacity: 0.16)), lineWidth: 1)
        }
    }

    // MARK: - Stars (Midnight / AMOLED / Daylight dark)

    private func drawStars(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let scale = max(0.65, min(1.35, min(size.width, size.height) / 620))
        let unit = min(size.width, size.height)

        // Faint nebula wash.
        let nebulaCenter = CGPoint(x: size.width * 0.24, y: size.height * 0.22)
        let nebulaRadius = unit * 0.66
        context.fill(
            Path(ellipseIn: CGRect(
                x: nebulaCenter.x - nebulaRadius,
                y: nebulaCenter.y - nebulaRadius,
                width: nebulaRadius * 2,
                height: nebulaRadius * 2
            )),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.50), scaled(0, opacity: 0)]),
                center: nebulaCenter,
                startRadius: 0,
                endRadius: nebulaRadius
            )
        )

        let count = 72
        for index in 0..<count {
            let x = CGFloat(random(index, 1)) * size.width
            let y = CGFloat(random(index, 2)) * size.height
            let baseRadius = (0.65 + random(index, 3) * 1.8) * scale
            let strength = 0.25 + random(index, 4) * 0.7
            let twinkle: Double = time == 0
                ? 1
                : 0.66 + 0.34 * sin(time * (0.45 + random(index, 5) * 1.35) + random(index, 6) * .pi * 2)
            let pulseScale: Double = time == 0
                ? 1
                : 1 + 0.14 * sin(time * (0.6 + random(index, 7) * 1.1) + random(index, 8) * .pi * 2)
            let radius = CGFloat(baseRadius * pulseScale)
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .color(scaled(index, opacity: strength * twinkle))
            )

            if index % 9 == 0 {
                let arm = radius * 3.4
                var sparkle = Path()
                sparkle.move(to: CGPoint(x: x - arm, y: y))
                sparkle.addLine(to: CGPoint(x: x + arm, y: y))
                sparkle.move(to: CGPoint(x: x, y: y - arm))
                sparkle.addLine(to: CGPoint(x: x, y: y + arm))
                context.stroke(
                    sparkle,
                    with: .color(scaled(index, opacity: strength * twinkle * 0.8)),
                    style: StrokeStyle(lineWidth: 0.7 * scale, lineCap: .round)
                )
            }
        }
    }

    // MARK: - Waves (One Piece / Daylight)

    private func drawWaves(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        let scale = max(0.6, min(1.3, size.height / 640))
        let minSide = min(size.width, size.height)

        // Horizon glow.
        let glowCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.68)
        let glowRadius = minSide * 0.58
        context.fill(
            Path(ellipseIn: CGRect(
                x: glowCenter.x - glowRadius,
                y: glowCenter.y - glowRadius * 0.55,
                width: glowRadius * 2,
                height: glowRadius * 1.1
            )),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.45), scaled(0, opacity: 0)]),
                center: glowCenter,
                startRadius: 0,
                endRadius: glowRadius
            )
        )

        // Drifting cloud puffs.
        for index in 0..<4 {
            let x = size.width * (0.10 + Double(index) * 0.24) + CGFloat(sin(time * 0.08 + Double(index) * 1.3) * 16)
            let y = size.height * (0.15 + Double(index % 2) * 0.075)
            let w = size.width * (0.12 + random(index, 60) * 0.07)
            let h = 14 * scale
            let puff = Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h))
                .union(Path(ellipseIn: CGRect(x: x + w * 0.18, y: y - h * 0.55, width: w * 0.55, height: h * 1.15)))
                .union(Path(ellipseIn: CGRect(x: x + w * 0.42, y: y - h * 0.15, width: w * 0.5, height: h * 0.9)))
            context.fill(puff, with: .color(scaled(index, opacity: 0.16)))
        }

        // Compass rose — a subtle nautical mark in the upper corner.
        let compassCenter = CGPoint(x: size.width * 0.87, y: size.height * 0.18)
        let compassRadius = minSide * 0.062 * scale
        let compassRotation = time * 0.035
        let compassRect = CGRect(
            x: compassCenter.x - compassRadius,
            y: compassCenter.y - compassRadius,
            width: compassRadius * 2,
            height: compassRadius * 2
        )
        context.stroke(
            Path(ellipseIn: compassRect),
            with: .color(scaled(0, opacity: 0.42)),
            lineWidth: 1.0 * scale
        )
        let innerCompass = compassRect.insetBy(dx: compassRadius * 0.18, dy: compassRadius * 0.18)
        context.stroke(
            Path(ellipseIn: innerCompass),
            with: .color(scaled(0, opacity: 0.28)),
            lineWidth: 0.7 * scale
        )

        var rose = Path()
        for spoke in 0..<16 {
            let angle = Double(spoke) * .pi / 8 + compassRotation
            let radius = compassRadius * (spoke % 2 == 0 ? 0.94 : 0.32)
            let tip = point(compassCenter, angle: angle, radius: radius)
            if spoke == 0 {
                rose.move(to: tip)
            } else {
                rose.addLine(to: tip)
            }
        }
        rose.closeSubpath()
        context.fill(rose, with: .color(scaled(0, opacity: 0.38)))
        let hub = CGRect(
            x: compassCenter.x - compassRadius * 0.10,
            y: compassCenter.y - compassRadius * 0.10,
            width: compassRadius * 0.20,
            height: compassRadius * 0.20
        )
        context.fill(Path(ellipseIn: hub), with: .color(scaled(0, opacity: 0.52)))

        // Small sailing ship on the horizon, gently bobbing when animated.
        let bob = CGFloat(sin(time * 0.8)) * 1.8 * scale
        let shipX = size.width * 0.19
        let shipY = size.height * 0.655 + bob
        let s = minSide * 0.044 * scale

        var hull = Path()
        hull.move(to: CGPoint(x: shipX - s, y: shipY))
        hull.addQuadCurve(
            to: CGPoint(x: shipX + s, y: shipY),
            control: CGPoint(x: shipX, y: shipY + s * 0.48)
        )
        hull.addLine(to: CGPoint(x: shipX + s * 0.72, y: shipY))
        hull.closeSubpath()
        context.fill(hull, with: .color(scaled(0, opacity: 0.58)))

        var mast = Path()
        mast.move(to: CGPoint(x: shipX, y: shipY))
        mast.addLine(to: CGPoint(x: shipX, y: shipY - s * 1.95))
        context.stroke(mast, with: .color(scaled(0, opacity: 0.55)), lineWidth: 1.2 * scale)

        var mainSail = Path()
        mainSail.move(to: CGPoint(x: shipX - s * 0.07, y: shipY - s * 1.78))
        mainSail.addQuadCurve(
            to: CGPoint(x: shipX - s * 1.00, y: shipY - s * 0.88),
            control: CGPoint(x: shipX - s * 0.72, y: shipY - s * 1.18)
        )
        mainSail.addQuadCurve(
            to: CGPoint(x: shipX - s * 0.07, y: shipY - s * 0.32),
            control: CGPoint(x: shipX - s * 0.56, y: shipY - s * 0.54)
        )
        mainSail.closeSubpath()
        context.fill(mainSail, with: .color(scaled(0, opacity: 0.46)))

        var foreSail = Path()
        foreSail.move(to: CGPoint(x: shipX + s * 0.08, y: shipY - s * 1.55))
        foreSail.addQuadCurve(
            to: CGPoint(x: shipX + s * 0.78, y: shipY - s * 0.84),
            control: CGPoint(x: shipX + s * 0.54, y: shipY - s * 1.10)
        )
        foreSail.addQuadCurve(
            to: CGPoint(x: shipX + s * 0.08, y: shipY - s * 0.38),
            control: CGPoint(x: shipX + s * 0.44, y: shipY - s * 0.56)
        )
        foreSail.closeSubpath()
        context.fill(foreSail, with: .color(scaled(0, opacity: 0.38)))

        var pennant = Path()
        pennant.move(to: CGPoint(x: shipX, y: shipY - s * 1.95))
        pennant.addLine(to: CGPoint(x: shipX + s * 0.44, y: shipY - s * 1.79))
        pennant.addLine(to: CGPoint(x: shipX, y: shipY - s * 1.63))
        pennant.closeSubpath()
        context.fill(pennant, with: .color(scaled(0, opacity: 0.50)))

        if motion {
        // Layered ocean swells.
        let layerCount = 5
        for layer in 0..<layerCount {
            let progress = Double(layer) / Double(layerCount - 1)
            let baseY = size.height * CGFloat(0.68 + progress * 0.27)
            let amplitude = size.height * CGFloat(0.012 + progress * 0.022)
            let speed = (0.35 + progress * 0.23) * (layer % 2 == 0 ? 1 : -0.8)
            let phase = time * speed + Double(layer) * 1.35
            var crest = Path()
            var x: CGFloat = -24
            var first = true
            while x <= size.width + 24 {
                let u = Double(x / max(size.width, 1))
                let y = baseY
                    + CGFloat(sin(u * .pi * 2.2 + phase) * Double(amplitude))
                    + CGFloat(sin(u * .pi * 5.1 + phase * 1.4 + Double(layer)) * Double(amplitude) * 0.28)
                let point = CGPoint(x: x, y: y)
                if first {
                    crest.move(to: point)
                    first = false
                } else {
                    crest.addLine(to: point)
                }
                x += 10
            }

            var fill = crest
            fill.addLine(to: CGPoint(x: size.width + 24, y: size.height + 4))
            fill.addLine(to: CGPoint(x: -24, y: size.height + 4))
            fill.closeSubpath()
            context.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [
                        scaled(layer, opacity: 0.40 - progress * 0.04),
                        scaled(layer, opacity: 0.02),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: baseY - amplitude),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height)
                )
            )
            context.stroke(
                crest,
                with: .color(scaled(layer, opacity: 0.50 - progress * 0.16)),
                style: StrokeStyle(lineWidth: max(0.7, (1.25 - progress * 0.45) * scale), lineCap: .round)
            )
        }

        // Sea foam glints.
        for index in 0..<10 {
            let x = size.width * CGFloat(0.08 + random(index, 67) * 0.84) + CGFloat(sin(time * 0.5 + Double(index)) * 10)
            let y = size.height * CGFloat(0.83 + random(index, 68) * 0.12) + CGFloat(sin(time * 0.7 + Double(index) * 1.2) * 4)
            let r = (1.0 + random(index, 69) * 1.8) * scale
            let rect = CGRect(x: x, y: y, width: r * 2, height: r * 2)
            let twinkle: Double = time == 0 ? 1 : 0.45 + 0.55 * sin(time * (0.8 + random(index, 70)) + random(index, 71) * 6)
            context.fill(Path(ellipseIn: rect), with: .color(scaled(index, opacity: 0.28 * twinkle)))
        }
        }
    }

    // MARK: - Flames (Demon Slayer)

    private func drawFlames(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        let scale = max(0.6, min(1.3, size.height / 620))
        let minSide = min(size.width, size.height)

        if motion {
        // Warm breathing glow at the bottom edge.
        let breathe: Double = time == 0 ? 0.9 : 0.82 + 0.18 * sin(time * 1.05)
        let glowCenter = CGPoint(x: size.width * 0.5, y: size.height * 1.02)
        let glowRadius = minSide * 0.75
        context.fill(
            Path(ellipseIn: CGRect(
                x: glowCenter.x - glowRadius,
                y: glowCenter.y - glowRadius * 0.62,
                width: glowRadius * 2,
                height: glowRadius * 1.24
            )),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.48 * breathe), scaled(0, opacity: 0)]),
                center: glowCenter,
                startRadius: 0,
                endRadius: glowRadius
            )
        )
        }

        // Checkered haori motif fading out of the top-right corner.
        let cell = max(8, min(16, size.height / 52))
        let columns = 10
        let rows = 12
        let originX = size.width - cell * CGFloat(columns) - 4
        let originY = -cell * 0.8
        for row in 0..<rows {
            for column in 0..<columns where (row + column) % 2 == 0 {
                let fade = (1 - Double(column) / Double(columns)) * (1 - Double(row) / Double(rows))
                let factor = 0.42 * fade * fade
                guard factor > 0.012 else { continue }
                let rect = CGRect(
                    x: originX + CGFloat(column) * cell,
                    y: originY + CGFloat(row) * cell,
                    width: cell - 1.2,
                    height: cell - 1.2
                )
                context.fill(
                    Path(roundedRect: rect, cornerRadius: 1),
                    with: .color(scaled(row, opacity: factor))
                )
            }
        }

        // Stylised flame tongues.
        let count = 12
        for index in 0..<count {
            let phase = Double(index) * 1.37
            let x = size.width * CGFloat(0.035 + Double(index) / Double(count - 1) * 0.93)
            let height = size.height * CGFloat(0.10 + random(index, 5) * 0.14)
            let width = height * CGFloat(0.42 + random(index, 6) * 0.12)
            let baseY = size.height + height * 0.10
            let sway = CGFloat(sin(time * 1.1 + phase) * 10) * scale
            let breathing = 1 + 0.045 * sin(time * 1.45 + phase)
            let flameHeight = height * CGFloat(breathing)
            let tip = CGPoint(x: x + sway, y: baseY - flameHeight)

            var flame = Path()
            flame.move(to: CGPoint(x: x - width * 0.5, y: baseY))
            flame.addCurve(
                to: tip,
                control1: CGPoint(x: x - width * 0.62, y: baseY - flameHeight * 0.42),
                control2: CGPoint(x: tip.x - width * 0.18, y: baseY - flameHeight * 0.74)
            )
            flame.addCurve(
                to: CGPoint(x: x + width * 0.5, y: baseY),
                control1: CGPoint(x: tip.x + width * 0.24, y: baseY - flameHeight * 0.62),
                control2: CGPoint(x: x + width * 0.60, y: baseY - flameHeight * 0.30)
            )
            flame.closeSubpath()
            context.fill(
                flame,
                with: .linearGradient(
                    Gradient(colors: [
                        scaled(index, opacity: 0.44),
                        scaled(index, opacity: 0.10),
                    ]),
                    startPoint: CGPoint(x: x, y: baseY),
                    endPoint: tip
                )
            )

            let inner = flame.applying(
                CGAffineTransform(translationX: x, y: baseY)
                    .scaledBy(x: 0.46, y: 0.62)
                    .translatedBy(x: -x, y: -baseY)
            )
            context.fill(inner, with: .color(scaled(index + 1, opacity: 0.20)))
        }

        if motion {
        // Rising embers and drifting motes.
        let emberCount = 28
        let span = Double(size.height) * 0.92 + 80
        for index in 0..<emberCount {
            let speed = 18 + random(index, 7) * 42
            let baseX = random(index, 8) * Double(size.width)
            let phase = random(index, 9) * span
            let progress = time == 0
                ? random(index, 10)
                : wrap(phase + time * speed, span) / span
            let y = size.height - CGFloat(progress) * CGFloat(span)
            let x = CGFloat(baseX) + CGFloat(sin(time * 0.8 + Double(index)) * 14) * scale
            let radius = CGFloat(1.0 + random(index, 11) * 2.2) * scale
            let pulse: Double = time == 0
                ? 1
                : 0.55 + 0.45 * sin(time * (1.4 + random(index, 12) * 1.6) + random(index, 13) * 6)
            let edgeFade = 0.45 + 0.55 * sin(progress * .pi)
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .color(scaled(index, opacity: (0.26 + random(index, 14) * 0.34) * pulse * edgeFade))
            )
            if index % 5 == 0 {
                let arm = radius * 2.4
                var spark = Path()
                spark.move(to: CGPoint(x: x - arm, y: y))
                spark.addLine(to: CGPoint(x: x + arm, y: y))
                spark.move(to: CGPoint(x: x, y: y - arm))
                spark.addLine(to: CGPoint(x: x, y: y + arm))
                context.stroke(
                    spark,
                    with: .color(scaled(index, opacity: 0.28 * pulse * edgeFade)),
                    style: StrokeStyle(lineWidth: 0.6 * scale, lineCap: .round)
                )
            }
        }
        }
    }

    // MARK: - Portal (Solo Leveling)

    private func drawPortal(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        let minSide = min(size.width, size.height)
        let scale = max(0.65, min(1.25, minSide / 620))
        let unit = minSide * 0.42
        let center = CGPoint(x: size.width * 0.80, y: size.height * 0.25)

        // Gate bloom.
        let glowRadius = unit * 1.55
        context.fill(
            Path(ellipseIn: CGRect(
                x: center.x - glowRadius,
                y: center.y - glowRadius,
                width: glowRadius * 2,
                height: glowRadius * 2
            )),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.62), scaled(0, opacity: 0)]),
                center: center,
                startRadius: 0,
                endRadius: glowRadius
            )
        )

        // Rotating gate rays.
        let rayCount = 18
        for index in 0..<rayCount {
            let angle = Double(index) * (.pi * 2 / Double(rayCount)) + time * 0.18
            let inner = unit * 0.47
            let outer = unit * (index % 2 == 0 ? 0.86 : 0.70)
            var ray = Path()
            ray.move(to: point(center, angle: angle, radius: inner))
            ray.addLine(to: point(center, angle: angle, radius: outer))
            context.stroke(
                ray,
                with: .color(scaled(index, opacity: index % 2 == 0 ? 0.34 : 0.17)),
                style: StrokeStyle(lineWidth: (index % 2 == 0 ? 1.25 : 0.8) * scale, lineCap: .round)
            )
        }

        if motion {
        // Concentric rune rings, some dashing around the core.
        for ring in 0..<6 {
            let pulse = 1 + 0.018 * sin(time * 0.9 + Double(ring) * 0.8)
            let radius = unit * CGFloat((0.25 + Double(ring) * 0.14) * pulse)
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            let dashed = ring % 2 == 1
            let dash: [CGFloat] = dashed ? [5, 9] : []
            let dashPhase = CGFloat(time * (dashed ? -18 : 6))
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(scaled(ring, opacity: 0.46 - Double(ring) * 0.052)),
                style: StrokeStyle(
                    lineWidth: max(0.7, (1.6 - Double(ring) * 0.14) * scale),
                    lineCap: .round,
                    dash: dash,
                    dashPhase: dashPhase
                )
            )
        }
        }

        // Rune ticks around the outer rim.
        for tick in 0..<24 {
            let angle = Double(tick) * (.pi * 2 / 24) - time * 0.12
            let inner = unit * 0.91
            let outer = unit * (tick % 3 == 0 ? 1.00 : 0.96)
            var mark = Path()
            mark.move(to: point(center, angle: angle, radius: inner))
            mark.addLine(to: point(center, angle: angle, radius: outer))
            context.stroke(
                mark,
                with: .color(scaled(tick, opacity: tick % 3 == 0 ? 0.34 : 0.18)),
                style: StrokeStyle(lineWidth: 0.9 * scale, lineCap: .round)
            )
        }

        // Glowing core and a faint gate seam.
        let coreRadius = unit * CGFloat(0.14 * (1 + 0.05 * sin(time * 1.25)))
        let coreRect = CGRect(
            x: center.x - coreRadius,
            y: center.y - coreRadius,
            width: coreRadius * 2,
            height: coreRadius * 2
        )
        context.fill(
            Path(ellipseIn: coreRect),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.92), scaled(0, opacity: 0.18), scaled(0, opacity: 0)]),
                center: center,
                startRadius: 0,
                endRadius: coreRadius
            )
        )
        var seam = Path()
        seam.move(to: point(center, angle: -0.55, radius: unit * 0.10))
        seam.addLine(to: point(center, angle: 0.55, radius: unit * 0.10))
        context.stroke(seam, with: .color(scaled(0, opacity: 0.40)), style: StrokeStyle(lineWidth: 1.6 * scale, lineCap: .round))

        if motion {
        // Orbiting energy motes.
        for index in 0..<28 {
            let direction = index % 2 == 0 ? 1.0 : -1.0
            let angle = random(index, 11) * .pi * 2
                + time * (0.12 + random(index, 12) * 0.25) * direction
            let radius = unit * (0.18 + random(index, 13) * 0.96)
            let position = point(center, angle: angle, radius: radius)
            let side = CGFloat((1.2 + random(index, 14) * 2.2) * scale * 0.8)
            let twinkle: Double = time == 0
                ? 1
                : 0.55 + 0.45 * sin(time * (1.1 + random(index, 15) * 1.6) + random(index, 16) * 6)
            let rect = CGRect(x: position.x - side, y: position.y - side, width: side * 2, height: side * 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .color(scaled(index, opacity: (0.26 + random(index, 17) * 0.34) * twinkle))
            )
        }

        // Rising shadow motes across the lower chat area.
        let moteSpan = Double(size.height) * 0.95 + 60
        for index in 0..<16 {
            let speed = 10 + random(index, 21) * 22
            let baseX = random(index, 22) * Double(size.width)
            let phase = random(index, 23) * moteSpan
            let progress = time == 0
                ? random(index, 24)
                : wrap(phase + time * speed, moteSpan) / moteSpan
            let y = size.height - CGFloat(progress) * CGFloat(moteSpan)
            let x = CGFloat(baseX) + CGFloat(sin(time * 0.5 + Double(index) * 1.4) * 16)
            let side = CGFloat((1.0 + random(index, 25) * 2.0) * scale * 0.85)
            let alpha = 0.20 + random(index, 26) * 0.25
            let edgeFade = 0.35 + 0.65 * sin(progress * .pi)
            let rect = CGRect(x: x - side, y: y - side, width: side * 2, height: side * 2)
            context.fill(
                Path(roundedRect: rect, cornerRadius: side * 0.35),
                with: .color(scaled(index, opacity: alpha * edgeFade))
            )
        }
        }
    }

    // MARK: - Sakura

    private func drawSakura(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        let scale = max(0.65, min(1.3, min(size.width, size.height) / 640))
        let minSide = min(size.width, size.height)

        // Soft halo in the upper-right.
        let glowCenter = CGPoint(x: size.width * 0.78, y: size.height * 0.22)
        let glowRadius = minSide * 0.56
        let glowPulse: Double = time == 0 ? 1 : 0.9 + 0.1 * sin(time * 0.5)
        context.fill(
            Path(ellipseIn: CGRect(
                x: glowCenter.x - glowRadius,
                y: glowCenter.y - glowRadius,
                width: glowRadius * 2,
                height: glowRadius * 2
            )),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.50 * glowPulse), scaled(0, opacity: 0)]),
                center: glowCenter,
                startRadius: 0,
                endRadius: glowRadius
            )
        )

        // Branch reaching in from the top-right corner.
        let sway = time == 0 ? 0.0 : sin(time * 0.35) * 0.012
        let branchTint = 0.42
        var branch = Path()
        branch.move(to: CGPoint(x: size.width * 1.02, y: -6))
        branch.addCurve(
            to: CGPoint(x: size.width * 0.67, y: size.height * 0.17),
            control1: CGPoint(x: size.width * 0.88, y: size.height * 0.005),
            control2: CGPoint(x: size.width * 0.78, y: size.height * 0.08)
        )
        branch.addCurve(
            to: CGPoint(x: size.width * 0.50, y: size.height * 0.28),
            control1: CGPoint(x: size.width * 0.60, y: size.height * 0.20),
            control2: CGPoint(x: size.width * 0.55, y: size.height * 0.23)
        )
        context.stroke(
            branch,
            with: .color(scaled(0, opacity: branchTint)),
            style: StrokeStyle(lineWidth: 3.2 * scale, lineCap: .round, lineJoin: .round)
        )

        var twig = Path()
        twig.move(to: CGPoint(x: size.width * 0.79, y: size.height * 0.09))
        twig.addQuadCurve(
            to: CGPoint(x: size.width * 0.87, y: size.height * 0.29),
            control: CGPoint(x: size.width * 0.85, y: size.height * 0.18)
        )
        context.stroke(
            twig,
            with: .color(scaled(0, opacity: branchTint * 0.78)),
            style: StrokeStyle(lineWidth: 2.0 * scale, lineCap: .round)
        )

        var twig2 = Path()
        twig2.move(to: CGPoint(x: size.width * 0.65, y: size.height * 0.18))
        twig2.addQuadCurve(
            to: CGPoint(x: size.width * 0.56, y: size.height * 0.12),
            control: CGPoint(x: size.width * 0.60, y: size.height * 0.15)
        )
        context.stroke(
            twig2,
            with: .color(scaled(0, opacity: branchTint * 0.70)),
            style: StrokeStyle(lineWidth: 1.6 * scale, lineCap: .round)
        )

        let blossoms: [(x: Double, y: Double, r: Double, phase: Double)] = [
            (0.87, 0.10, 14, 0.0),
            (0.80, 0.18, 11, 1.2),
            (0.72, 0.135, 12, 2.4),
            (0.86, 0.25, 10, 0.7),
            (0.63, 0.20, 10, 1.9),
            (0.55, 0.27, 9, 3.0),
            (0.60, 0.13, 8, 4.1),
        ]
        for (index, blossom) in blossoms.enumerated() {
            let rotation = Double(index) * 0.7 + sway + (time == 0 ? 0 : sin(time * 0.5 + blossom.phase) * 0.05)
            let pulse = time == 0 ? 1 : 1 + 0.025 * sin(time * 0.85 + blossom.phase)
            drawBlossom(
                &context,
                center: CGPoint(x: size.width * CGFloat(blossom.x), y: size.height * CGFloat(blossom.y)),
                radius: CGFloat(blossom.r) * scale * CGFloat(pulse),
                rotation: rotation,
                strength: 0.58
            )
        }

        if motion {
        // Twinkling sparkles.
        for index in 0..<16 {
            let x = size.width * CGFloat(0.08 + random(index, 21) * 0.84)
            let y = size.height * CGFloat(0.10 + random(index, 22) * 0.76)
            let pulse: Double = time == 0
                ? 1
                : 0.25 + 0.75 * abs(sin(time * (0.7 + random(index, 23) * 1.4) + random(index, 24) * 6))
            let arm = CGFloat(2.2 + random(index, 25) * 3.0) * scale
            var spark = Path()
            spark.move(to: CGPoint(x: x - arm, y: y))
            spark.addLine(to: CGPoint(x: x + arm, y: y))
            spark.move(to: CGPoint(x: x, y: y - arm))
            spark.addLine(to: CGPoint(x: x, y: y + arm))
            context.stroke(
                spark,
                with: .color(scaled(index, opacity: 0.42 * pulse)),
                style: StrokeStyle(lineWidth: 0.75 * scale, lineCap: .round)
            )
        }

        // Drifting petals.
        let petalCount = 28
        let spanY = Double(size.height) + 60
        for index in 0..<petalCount {
            let speedY = 16 + random(index, 31) * 28
            let startY = random(index, 32) * spanY
            let progress = time == 0
                ? random(index, 35)
                : wrap(startY + time * speedY, spanY)
            let y = CGFloat(progress) - 30
            let baseX = random(index, 33) * Double(size.width)
            let drift = sin(time * (0.4 + random(index, 36) * 0.5) + random(index, 37) * 6)
                * min(70, Double(size.width) * 0.06)
            let x = CGFloat(wrap(baseX + drift + 40, Double(size.width) + 40)) - 20
            let angle = random(index, 34) * .pi * 2 + time * (0.35 + random(index, 38) * 0.55)
            let length = CGFloat(5 + random(index, 39) * 5.5) * scale
            let width = length * 0.52
            let petal = sakuraPetalPath(length: length, width: width)
                .applying(
                    CGAffineTransform(translationX: x, y: y)
                        .rotated(by: CGFloat(angle))
                        .translatedBy(x: -length * 0.5, y: 0)
                )
            let strength = 0.30 + random(index, 40) * 0.32
            context.fill(petal, with: .color(scaled(index, opacity: strength)))
        }
        }
    }

    private func sakuraPetalPath(length: CGFloat, width: CGFloat) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(
            to: CGPoint(x: length, y: 0),
            control1: CGPoint(x: length * 0.22, y: -width),
            control2: CGPoint(x: length * 0.78, y: -width * 0.70)
        )
        // Characteristic notched tip of a cherry blossom petal.
        path.addLine(to: CGPoint(x: length * 0.84, y: 0))
        path.addCurve(
            to: .zero,
            control1: CGPoint(x: length * 0.78, y: width * 0.70),
            control2: CGPoint(x: length * 0.22, y: width)
        )
        path.closeSubpath()
        return path
    }

    private func drawBlossom(
        _ context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        rotation: Double,
        strength: Double
    ) {
        for petal in 0..<5 {
            let angle = rotation + Double(petal) * (.pi * 2 / 5)
            let petalPath = sakuraPetalPath(length: radius, width: radius * 0.50)
                .applying(CGAffineTransform(rotationAngle: CGFloat(angle)))
                .applying(CGAffineTransform(translationX: center.x, y: center.y))
            context.fill(petalPath, with: .color(scaled(petal, opacity: strength)))
        }

        // Stamens and a tiny bright center.
        for stamen in 0..<5 {
            let angle = rotation + Double(stamen) * (.pi * 2 / 5) + .pi / 5
            let length = radius * 0.42
            let tip = point(center, angle: angle, radius: Double(length))
            var line = Path()
            line.move(to: center)
            line.addLine(to: tip)
            context.stroke(
                line,
                with: .color(scaled(stamen, opacity: strength * 0.85)),
                style: StrokeStyle(lineWidth: max(0.55, radius * 0.05), lineCap: .round)
            )
            let dotRadius = max(0.7, radius * 0.07)
            context.fill(
                Path(ellipseIn: CGRect(
                    x: tip.x - dotRadius,
                    y: tip.y - dotRadius,
                    width: dotRadius * 2,
                    height: dotRadius * 2
                )),
                with: .color(scaled(stamen, opacity: strength * 1.1))
            )
        }
        let coreRadius = max(1.0, radius * 0.16)
        context.fill(
            Path(ellipseIn: CGRect(
                x: center.x - coreRadius,
                y: center.y - coreRadius,
                width: coreRadius * 2,
                height: coreRadius * 2
            )),
            with: .color(scaled(0, opacity: strength * 1.2))
        )
    }

    // MARK: - Gotham

    private func drawGotham(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        let scale = max(0.6, min(1.3, size.height / 640))
        let minSide = min(size.width, size.height)
        let signalPulse: Double = time == 0 ? 1 : 0.86 + 0.14 * sin(time * 0.75)

        // Back skyline layer.
        drawSkylineLayer(
            &context,
            size: size,
            time: time,
            seedOffset: 100,
            buildingCount: 17,
            heightRange: 0.10...0.22,
            baseOpacity: 0.30,
            scale: scale
        )

        if motion {
        // Drifting fog bands between the skyline layers.
        for index in 0..<4 {
            let width = size.width * CGFloat(0.30 + random(index, 73) * 0.20)
            let height = size.height * CGFloat(0.06 + random(index, 74) * 0.045)
            let drift = time * (5 + Double(index) * 2.2)
            let x = CGFloat(wrap(random(index, 71) * Double(size.width) + drift, Double(size.width) + Double(width) * 2)) - width
            let y = size.height * CGFloat(0.56 + random(index, 72) * 0.34) + CGFloat(sin(time * 0.2 + Double(index)) * 8)
            let rect = CGRect(x: x - width, y: y - height, width: width * 2, height: height * 2)
            let fogPulse: Double = time == 0 ? 0.9 : 0.75 + 0.25 * sin(time * 0.3 + Double(index) * 1.7)
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [scaled(index, opacity: 0.22 * fogPulse), scaled(index, opacity: 0)]),
                    center: CGPoint(x: x, y: y),
                    startRadius: 0,
                    endRadius: width
                )
            )
        }
        }

        // Bat-signal beam, halo, and disc.
        let signalCenter = CGPoint(x: size.width * 0.78, y: size.height * 0.20)
        let signalRadius = minSide * 0.085 * scale
        let beam = Path { path in
            path.move(to: CGPoint(x: signalCenter.x - signalRadius * 0.8, y: signalCenter.y + signalRadius * 0.3))
            path.addLine(to: CGPoint(x: signalCenter.x - signalRadius * 8.0, y: size.height * 0.94))
            path.addLine(to: CGPoint(x: signalCenter.x + signalRadius * 3.0, y: size.height * 0.98))
            path.addLine(to: CGPoint(x: signalCenter.x + signalRadius * 0.8, y: signalCenter.y + signalRadius * 0.3))
            path.closeSubpath()
        }
        context.fill(
            beam,
            with: .linearGradient(
                Gradient(colors: [
                    scaled(0, opacity: 0.40 * signalPulse),
                    scaled(0, opacity: 0.015),
                ]),
                startPoint: signalCenter,
                endPoint: CGPoint(x: signalCenter.x - signalRadius * 6, y: size.height)
            )
        )

        let haloRadius = signalRadius * 4.2
        context.fill(
            Path(ellipseIn: CGRect(
                x: signalCenter.x - haloRadius,
                y: signalCenter.y - haloRadius,
                width: haloRadius * 2,
                height: haloRadius * 2
            )),
            with: .radialGradient(
                Gradient(colors: [scaled(0, opacity: 0.26 * signalPulse), scaled(0, opacity: 0)]),
                center: signalCenter,
                startRadius: signalRadius * 0.35,
                endRadius: haloRadius
            )
        )

        let discRect = CGRect(
            x: signalCenter.x - signalRadius,
            y: signalCenter.y - signalRadius,
            width: signalRadius * 2,
            height: signalRadius * 2
        )
        context.drawLayer { layer in
            layer.fill(
                Path(ellipseIn: discRect),
                with: .color(scaled(0, opacity: 0.62 * signalPulse))
            )
            layer.blendMode = .destinationOut
            layer.fill(batPath(center: signalCenter, radius: signalRadius * 0.9), with: .color(.white))
        }

        // Front skyline layer.
        drawSkylineLayer(
            &context,
            size: size,
            time: time,
            seedOffset: 0,
            buildingCount: 20,
            heightRange: 0.07...0.29,
            baseOpacity: 0.52,
            scale: scale
        )

        if motion {
        // Diagonal Gotham rain.
        let dropCount = 74
        let span = Double(size.height) + 70
        for index in 0..<dropCount {
            let speed = 180 + random(index, 61) * 160
            let baseY = random(index, 62) * span
            let progress = time == 0
                ? baseY
                : wrap(baseY + time * speed, span)
            let y = CGFloat(progress) - 35
            let baseX = random(index, 63) * Double(size.width + 100)
            let x = CGFloat(wrap(baseX - Double(y) * 0.22, Double(size.width) + 100)) - 40
            let length = CGFloat(7 + random(index, 64) * 11) * scale
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x - length * 0.24, y: y + length))
            context.stroke(
                drop,
                with: .color(scaled(index, opacity: 0.16 + random(index, 65) * 0.30)),
                style: StrokeStyle(lineWidth: (0.7 + random(index, 66) * 0.6) * scale, lineCap: .round)
            )
        }
        }
    }

    private func drawSkylineLayer(
        _ context: inout GraphicsContext,
        size: CGSize,
        time: Double,
        seedOffset: Int,
        buildingCount: Int,
        heightRange: ClosedRange<Double>,
        baseOpacity: Double,
        scale: CGFloat
    ) {
        let slot = size.width / CGFloat(buildingCount)
        for index in 0..<buildingCount {
            let seed = index + seedOffset
            let width = slot * CGFloat(0.62 + random(seed, 41) * 0.56) + 2
            let x = CGFloat(index) * slot + (slot - width) * 0.5
            let heightFactor = heightRange.lowerBound
                + random(seed, 42) * (heightRange.upperBound - heightRange.lowerBound)
            let height = size.height * CGFloat(heightFactor)
            let rect = CGRect(x: x, y: size.height - height, width: width, height: height)
            context.fill(Path(rect), with: .color(scaled(seed, opacity: baseOpacity)))

            // Art-deco stepped crown or antenna spire.
            if index % 5 == 0 {
                let crownWidth = width * 0.52
                let crownHeight = height * 0.16
                let crown = CGRect(
                    x: x + (width - crownWidth) * 0.5,
                    y: size.height - height - crownHeight,
                    width: crownWidth,
                    height: crownHeight
                )
                context.fill(Path(crown), with: .color(scaled(seed, opacity: baseOpacity)))
                let spire = CGRect(
                    x: x + width * 0.46,
                    y: size.height - height - crownHeight - 12 * scale,
                    width: max(1.2, width * 0.08),
                    height: 12 * scale
                )
                context.fill(Path(spire), with: .color(scaled(seed, opacity: baseOpacity)))
            } else if index % 7 == 0 {
                var antenna = Path()
                let antennaX = x + width * 0.5
                antenna.move(to: CGPoint(x: antennaX, y: size.height - height))
                antenna.addLine(to: CGPoint(x: antennaX, y: size.height - height - 15 * scale))
                context.stroke(
                    antenna,
                    with: .color(scaled(seed, opacity: baseOpacity * 0.85)),
                    style: StrokeStyle(lineWidth: max(0.8, scale), lineCap: .round)
                )
            }

            // Scattered lit windows, gently flickering when animated.
            let rows = max(1, Int(height / (13 * scale)))
            let cols = width > 18 ? 3 : 2
            for row in 0..<min(rows, 5) {
                for col in 0..<cols {
                    let windowSeed = seed * 53 + row * 11 + col
                    guard random(windowSeed, 43) > 0.42 else { continue }
                    let flicker: Double = time == 0
                        ? 1
                        : 0.52 + 0.48 * sin(time * (0.8 + random(windowSeed, 44) * 1.4) + random(windowSeed, 45) * 6)
                    let w = max(2.0, 3.0 * scale)
                    let h = max(2.6, 4.2 * scale)
                    let windowRect = CGRect(
                        x: x + width * (CGFloat(col) + 0.65) / CGFloat(cols + 1),
                        y: size.height - height + 8 * scale + CGFloat(row) * 12 * scale,
                        width: w,
                        height: h
                    )
                    context.fill(
                        Path(roundedRect: windowRect, cornerRadius: 0.6),
                        with: .color(scaled(seed, opacity: 0.48 * flicker))
                    )
                }
            }
        }
    }

    private func batPath(center: CGPoint, radius s: CGFloat) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + x * s, y: center.y + y * s)
        }
        var bat = Path()
        bat.move(to: p(0, -0.26))
        // Right ear and shoulder.
        bat.addLine(to: p(0.16, -0.58))
        bat.addLine(to: p(0.30, -0.30))
        // Right wing.
        bat.addQuadCurve(to: p(0.96, -0.44), control: p(0.58, -0.64))
        bat.addQuadCurve(to: p(0.68, 0.18), control: p(0.90, -0.04))
        bat.addQuadCurve(to: p(0.44, 0.02), control: p(0.56, 0.12))
        bat.addQuadCurve(to: p(0.30, 0.28), control: p(0.38, 0.14))
        bat.addQuadCurve(to: p(0.12, 0.10), control: p(0.22, 0.18))
        bat.addQuadCurve(to: p(0, 0.34), control: p(0.08, 0.18))
        // Left half mirrored.
        bat.addQuadCurve(to: p(-0.12, 0.10), control: p(-0.08, 0.18))
        bat.addQuadCurve(to: p(-0.30, 0.28), control: p(-0.22, 0.18))
        bat.addQuadCurve(to: p(-0.44, 0.02), control: p(-0.38, 0.14))
        bat.addQuadCurve(to: p(-0.68, 0.18), control: p(-0.56, 0.12))
        bat.addQuadCurve(to: p(-0.96, -0.44), control: p(-0.90, -0.04))
        bat.addQuadCurve(to: p(-0.30, -0.30), control: p(-0.58, -0.64))
        bat.addLine(to: p(-0.16, -0.58))
        bat.closeSubpath()
        return bat
    }

    // MARK: - Matrix

    /// Original, resolution-independent glyph strokes. Drawing compact vector strokes instead
    /// of real font glyphs keeps the Matrix rain crisp and fast enough for 12 fps animation.
    static let matrixGlyphStrokes: [[(CGFloat, CGFloat, CGFloat, CGFloat)]] = [
        [(0.12, 0.14, 0.88, 0.14), (0.50, 0.14, 0.50, 0.52), (0.50, 0.52, 0.16, 0.90)],
        [(0.18, 0.22, 0.78, 0.22), (0.78, 0.22, 0.42, 0.86)],
        [(0.50, 0.08, 0.50, 0.22), (0.14, 0.22, 0.86, 0.22), (0.18, 0.22, 0.18, 0.62), (0.18, 0.62, 0.50, 0.90), (0.50, 0.90, 0.82, 0.62), (0.82, 0.62, 0.82, 0.22)],
        [(0.16, 0.18, 0.84, 0.18), (0.50, 0.18, 0.50, 0.82), (0.14, 0.82, 0.86, 0.82)],
        [(0.12, 0.18, 0.86, 0.18), (0.50, 0.18, 0.50, 0.84), (0.50, 0.84, 0.26, 0.84), (0.22, 0.18, 0.20, 0.62)],
        [(0.16, 0.26, 0.86, 0.26), (0.10, 0.52, 0.88, 0.52), (0.50, 0.08, 0.50, 0.90)],
        [(0.30, 0.08, 0.14, 0.38), (0.30, 0.20, 0.82, 0.20), (0.82, 0.20, 0.42, 0.88), (0.42, 0.54, 0.18, 0.64)],
        [(0.14, 0.16, 0.86, 0.16), (0.50, 0.16, 0.50, 0.52), (0.28, 0.52, 0.72, 0.52), (0.50, 0.52, 0.50, 0.92)],
        [(0.16, 0.14, 0.16, 0.72), (0.16, 0.72, 0.82, 0.72), (0.82, 0.14, 0.82, 0.90), (0.36, 0.34, 0.62, 0.34), (0.36, 0.52, 0.62, 0.52)],
        [(0.12, 0.24, 0.88, 0.24), (0.30, 0.08, 0.30, 0.90), (0.70, 0.08, 0.70, 0.90), (0.12, 0.72, 0.88, 0.72)],
        [(0.50, 0.08, 0.18, 0.46), (0.50, 0.08, 0.82, 0.46), (0.18, 0.46, 0.82, 0.46), (0.50, 0.46, 0.50, 0.92)],
        [(0.14, 0.18, 0.50, 0.18), (0.50, 0.18, 0.50, 0.52), (0.50, 0.52, 0.14, 0.52), (0.14, 0.18, 0.14, 0.52), (0.50, 0.52, 0.86, 0.52), (0.86, 0.52, 0.86, 0.90), (0.56, 0.72, 0.86, 0.72)],
        [(0.18, 0.14, 0.18, 0.84), (0.18, 0.14, 0.82, 0.14), (0.82, 0.14, 0.82, 0.84), (0.18, 0.84, 0.82, 0.84), (0.38, 0.40, 0.62, 0.40), (0.38, 0.58, 0.62, 0.58)],
        [(0.16, 0.20, 0.84, 0.20), (0.84, 0.20, 0.84, 0.62), (0.84, 0.62, 0.54, 0.90), (0.16, 0.42, 0.66, 0.42), (0.36, 0.42, 0.36, 0.72)],
        [(0.50, 0.06, 0.50, 0.28), (0.18, 0.28, 0.82, 0.28), (0.18, 0.28, 0.18, 0.56), (0.82, 0.28, 0.82, 0.56), (0.18, 0.56, 0.50, 0.56), (0.82, 0.56, 0.50, 0.56), (0.50, 0.56, 0.50, 0.92)],
        [(0.14, 0.16, 0.44, 0.16), (0.44, 0.16, 0.44, 0.50), (0.14, 0.50, 0.86, 0.50), (0.86, 0.50, 0.86, 0.88), (0.60, 0.70, 0.86, 0.70)],
        [(0.50, 0.08, 0.50, 0.38), (0.18, 0.38, 0.82, 0.38), (0.18, 0.38, 0.18, 0.80), (0.82, 0.38, 0.82, 0.80), (0.18, 0.80, 0.82, 0.80), (0.34, 0.58, 0.66, 0.58)],
        [(0.20, 0.14, 0.80, 0.14), (0.80, 0.14, 0.32, 0.44), (0.32, 0.44, 0.70, 0.44), (0.70, 0.44, 0.50, 0.90), (0.28, 0.68, 0.74, 0.68)],
    ]

    private func drawMatrix(_ context: inout GraphicsContext, size: CGSize, time: Double, motion: Bool = true) {
        let scale = max(0.65, min(1.25, min(size.width, size.height) / 620))
        let fontSize = 12.0 * scale
        let cellHeight = fontSize * 1.18
        let columnSpacing = 22 * scale
        let columnCount = min(Int(ceil(size.width / columnSpacing)), 44)

        // Subtle perspective grid along the lower edge.
        let gridStep = 42 * scale
        var grid = Path()
        var gridX: CGFloat = 0
        while gridX <= size.width {
            grid.move(to: CGPoint(x: gridX, y: size.height * 0.70))
            grid.addLine(to: CGPoint(x: gridX, y: size.height))
            gridX += gridStep
        }
        for row in 0..<5 {
            let y = size.height * (0.72 + CGFloat(row) * 0.062)
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(grid, with: .color(scaled(0, opacity: 0.16)), lineWidth: 0.8 * scale)

        // Slow scanline sweep when animated.
        if motion && time > 0 {
            let sweep = CGFloat(wrap(time * 0.07, 1.0) * Double(size.height))
            let sweepRect = CGRect(x: 0, y: sweep - 18, width: size.width, height: 36)
            context.fill(
                Path(sweepRect),
                with: .linearGradient(
                    Gradient(colors: [
                        scaled(0, opacity: 0),
                        scaled(0, opacity: 0.15),
                        scaled(0, opacity: 0),
                    ]),
                    startPoint: CGPoint(x: 0, y: sweepRect.minY),
                    endPoint: CGPoint(x: 0, y: sweepRect.maxY)
                )
            )
        }

        if motion {
        // Digital rain columns, bucketed into four brightness paths so the whole frame is just
        // four stroked paths instead of hundreds of text draws.
        var tails: [Path] = [Path(), Path(), Path(), Path()]
        let strokeWidth = max(0.95, fontSize * 0.10)
        let glyphPatterns = Self.matrixGlyphStrokes
        let glyphCount = glyphPatterns.count
        let glyphWidth = fontSize * 0.62
        let glyphHeight = fontSize * 0.84

        for column in 0..<columnCount {
            let seed = column + 1
            let x = columnSpacing * (CGFloat(column) + 0.5)
                + CGFloat((random(seed, 0) - 0.5) * columnSpacing * 0.22)
            let trailCount = 6 + Int(random(seed, 1) * 8)
            let span = Double(size.height) + Double(trailCount) * Double(cellHeight) + 80
            let speed = (32 + random(seed, 2) * 68) * scale
            let phase = random(seed, 3) * span
            let headY = -Double(trailCount) * Double(cellHeight) - 30
                + wrap(time * Double(speed) + phase, span)

            for row in 0..<trailCount {
                let y = headY - Double(row) * Double(cellHeight)
                if y < -Double(cellHeight) || y > Double(size.height) + Double(cellHeight) {
                    continue
                }
                let fade = row == 0 ? 1.0 : pow(1.0 - Double(row) / Double(trailCount), 1.7)
                if fade < 0.04 { continue }
                let bucket = row == 0 ? 3 : (fade > 0.60 ? 2 : (fade > 0.28 ? 1 : 0))
                let tick = Int(floor(time * (row == 0 ? 5.0 : 2.0) + random(seed, Double(row + 10)) * 30))
                let glyphIndex = abs(Int(random(
                    seed * 97 + row * 31 + tick,
                    Double(tick % 17)
                ) * Double(glyphCount))) % glyphCount
                let pattern = glyphPatterns[glyphIndex]
                let left = x - glyphWidth * 0.5
                let top = CGFloat(y) - glyphHeight * 0.5
                for segment in pattern {
                    tails[bucket].move(to: CGPoint(
                        x: left + segment.0 * glyphWidth,
                        y: top + segment.1 * glyphHeight
                    ))
                    tails[bucket].addLine(to: CGPoint(
                        x: left + segment.2 * glyphWidth,
                        y: top + segment.3 * glyphHeight
                    ))
                }
            }
        }

        let tailFactors: [Double] = [0.25, 0.42, 0.66]
        for bucket in 0..<3 {
            context.stroke(
                tails[bucket],
                with: .color(scaled(bucket + 1, opacity: tailFactors[bucket])),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .square)
            )
        }
        let headColor = isDark
            ? Color.white.opacity(min(1, opacity * 1.55))
            : scaled(1, opacity: 1.0)
        context.stroke(
            tails[3],
            with: .color(headColor),
            style: StrokeStyle(lineWidth: strokeWidth * 1.15, lineCap: .square)
        )
        }
    }
}

/// Lightweight, always-static version used inside the miniature theme preview cards.
struct ThemePreviewBackdrop: View {
    let kind: ThemeBackdrop
    let tint: Color
    let opacity: Double
    let isDark: Bool

    var body: some View {
        ThemeBackdropView(
            kind: kind,
            tint: tint,
            opacity: opacity,
            isDark: isDark,
            allowsAnimation: false
        )
    }
}
