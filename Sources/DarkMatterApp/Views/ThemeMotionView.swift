import AppKit
import QuartzCore
import SwiftUI

/// GPU-composited motion layer for theme backdrops. All artwork is still original vector work,
/// but movement is driven by Core Animation (transform, position, opacity, shape paths) rather
/// than re-drawing a Canvas every frame. That keeps ambient motion around ~1% CPU.
struct ThemeMotionView: NSViewRepresentable {
    let kind: ThemeBackdrop
    let tint: Color
    let opacity: Double
    let isDark: Bool

    func makeNSView(context: Context) -> MotionBackdropNSView {
        let view = MotionBackdropNSView()
        view.configure(kind: kind, tint: tint, opacity: opacity, isDark: isDark)
        return view
    }

    func updateNSView(_ nsView: MotionBackdropNSView, context: Context) {
        nsView.configure(kind: kind, tint: tint, opacity: opacity, isDark: isDark)
    }
}

final class MotionBackdropNSView: NSView {
    private var kind: ThemeBackdrop = .none
    private var tint: Color = .white
    private var opacity: Double = 0
    private var isDark = false
    private var signature = ""
    private var lastSize: CGSize = .zero
    private var needsRebuild = true

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.isGeometryFlipped = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(kind: ThemeBackdrop, tint: Color, opacity: Double, isDark: Bool) {
        let newSignature = "\(kind.rawValue)|\(isDark)|\(opacity)|\(String(describing: tint))"
        guard newSignature != signature else { return }
        self.kind = kind
        self.tint = tint
        self.opacity = opacity
        self.isDark = isDark
        signature = newSignature
        needsRebuild = true
        if bounds.width > 1, bounds.height > 1 {
            rebuild(size: bounds.size)
        }
    }

    override func layout() {
        super.layout()
        guard bounds.width > 1, bounds.height > 1 else { return }
        if bounds.size != lastSize || needsRebuild {
            rebuild(size: bounds.size)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, bounds.width > 1, bounds.height > 1 {
            rebuild(size: bounds.size)
        }
    }

    // MARK: - Setup

    private func rebuild(size: CGSize) {
        guard let root = layer else { return }
        lastSize = size
        needsRebuild = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.isGeometryFlipped = true
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        switch kind {
        case .none:
            break
        case .aurora:
            buildAurora(root: root, size: size)
        case .stars:
            buildStars(root: root, size: size)
        case .waves:
            buildWaves(root: root, size: size)
        case .flames:
            buildFlames(root: root, size: size)
        case .portal:
            buildPortal(root: root, size: size)
        case .sakura:
            buildSakura(root: root, size: size)
        case .gotham:
            buildGotham(root: root, size: size)
        case .matrix:
            buildMatrix(root: root, size: size)
        }
        CATransaction.commit()
    }

    // MARK: - Helpers

    private func random(_ index: Int, _ salt: Double = 0) -> Double {
        let value = sin(Double(index) * 12.9898 + salt * 78.233) * 43758.5453
        return value - floor(value)
    }

    private var baseColor: NSColor {
        NSColor(tint).usingColorSpace(.sRGB) ?? .white
    }

    private func color(_ factor: Double) -> CGColor {
        baseColor.withAlphaComponent(CGFloat(min(1, max(0, opacity * factor)))).cgColor
    }

    private func animation(
        keyPath: String,
        from: Any?,
        to: Any?,
        duration: CFTimeInterval,
        autoreverses: Bool = false,
        timeOffset: CFTimeInterval = 0,
        timing: CAMediaTimingFunctionName = .linear
    ) -> CABasicAnimation {
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = from
        anim.toValue = to
        anim.duration = duration
        anim.repeatCount = .infinity
        anim.autoreverses = autoreverses
        anim.timingFunction = CAMediaTimingFunction(name: timing)
        anim.timeOffset = timeOffset
        anim.isRemovedOnCompletion = false
        return anim
    }

    private func shapeLayer(path: CGPath, size: CGSize) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.path = path
        shape.frame = CGRect(origin: .zero, size: size)
        return shape
    }

    // MARK: - Aurora

    private func buildAurora(root: CALayer, size: CGSize) {
        let unit = min(size.width, size.height)
        let blobs: [(x: Double, y: Double, r: Double, sx: Double, sy: Double, phase: Double, strength: Double)] = [
            (0.18, 0.22, 0.64, 0.035, 0.028, 0.0, 0.90),
            (0.82, 0.16, 0.56, 0.030, 0.032, 1.9, 0.78),
            (0.58, 0.74, 0.70, 0.026, 0.022, 3.5, 0.62),
            (0.08, 0.88, 0.52, 0.032, 0.025, 5.1, 0.54),
        ]
        for (index, blob) in blobs.enumerated() {
            let radius = unit * CGFloat(blob.r)
            let layer = CAGradientLayer()
            layer.type = .radial
            layer.startPoint = CGPoint(x: 0.5, y: 0.5)
            layer.endPoint = CGPoint(x: 1.0, y: 1.0)
            layer.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
            let base = CGPoint(
                x: size.width * CGFloat(blob.x),
                y: size.height * CGFloat(blob.y)
            )
            layer.position = base
            layer.colors = [color(blob.strength), color(0)]
            layer.locations = [0, 1]

            let dx = size.width * CGFloat(blob.sx)
            let dy = size.height * CGFloat(blob.sy)
            let drift = CAKeyframeAnimation(keyPath: "position")
            drift.values = [
                CGPoint(x: base.x + dx, y: base.y + dy),
                CGPoint(x: base.x - dx, y: base.y + dy),
                CGPoint(x: base.x - dx, y: base.y - dy),
                CGPoint(x: base.x + dx, y: base.y - dy),
                CGPoint(x: base.x + dx, y: base.y + dy),
            ]
            drift.duration = 26 + Double(index) * 5
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            drift.timeOffset = blob.phase
            layer.add(drift, forKey: "drift")

            let pulse = animation(
                keyPath: "transform.scale",
                from: 1.0,
                to: 1.05,
                duration: 7 + Double(index) * 1.4,
                autoreverses: true,
                timeOffset: blob.phase,
                timing: .easeInEaseOut
            )
            layer.add(pulse, forKey: "pulse")
            root.addSublayer(layer)
        }
    }

    // MARK: - Stars

    private func buildStars(root: CALayer, size: CGSize) {
        let scale = max(0.65, min(1.35, min(size.width, size.height) / 620))
        let fullFrame = CGRect(origin: .zero, size: size)
        for index in 0..<18 {
            let x = size.width * CGFloat(random(index, 1))
            let y = size.height * CGFloat(random(index, 2))
            let arm = CGFloat(2.2 + random(index, 3) * 3.2) * scale
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x - arm, y: y))
            path.addLine(to: CGPoint(x: x + arm, y: y))
            path.move(to: CGPoint(x: x, y: y - arm))
            path.addLine(to: CGPoint(x: x, y: y + arm))
            let shape = CAShapeLayer()
            shape.path = path
            shape.frame = fullFrame
            shape.fillColor = nil
            shape.strokeColor = color(0.55)
            shape.lineWidth = 0.8 * scale
            shape.lineCap = .round
            let duration = 1.6 + random(index, 4) * 2.2
            let twinkle = animation(
                keyPath: "opacity",
                from: 0.10,
                to: 0.85,
                duration: duration,
                autoreverses: true,
                timeOffset: random(index, 5) * duration,
                timing: .easeInEaseOut
            )
            shape.add(twinkle, forKey: "twinkle")
            root.addSublayer(shape)
        }
    }

    // MARK: - Waves

    private func buildWaves(root: CALayer, size: CGSize) {
        let scale = max(0.6, min(1.3, size.height / 640))
        let tileWidth = max(260, size.width * 0.55)
        let layerCount = 5
        let fullFrame = CGRect(origin: .zero, size: size)

        for wave in 0..<layerCount {
            let progress = Double(wave) / Double(layerCount - 1)
            let baseY = size.height * CGFloat(0.68 + progress * 0.27)
            let amplitude = size.height * CGFloat(0.012 + progress * 0.022)
            let phase = Double(wave) * 1.35
            let fillPath = CGMutablePath()
            let crestPath = CGMutablePath()
            var x: CGFloat = -tileWidth
            let endX = size.width + tileWidth + 12
            var first = true
            while x <= endX {
                let u = Double(x / tileWidth) * 2 * .pi * 2.0
                let y = baseY
                    + CGFloat(sin(u + phase) * Double(amplitude))
                    + CGFloat(sin(u * 2 + phase * 1.4 + Double(wave)) * Double(amplitude) * 0.28)
                let point = CGPoint(x: x, y: y)
                if first {
                    fillPath.move(to: point)
                    crestPath.move(to: point)
                    first = false
                } else {
                    fillPath.addLine(to: point)
                    crestPath.addLine(to: point)
                }
                x += 12
            }
            fillPath.addLine(to: CGPoint(x: endX, y: size.height + 4))
            fillPath.addLine(to: CGPoint(x: -tileWidth, y: size.height + 4))
            fillPath.closeSubpath()

            let duration = CFTimeInterval(tileWidth) / CFTimeInterval(16 + Double(wave) * 3)
            let direction: CGFloat = wave % 2 == 0 ? -1 : 1
            let offset = random(wave, 80) * duration

            let fillLayer = CAShapeLayer()
            fillLayer.path = fillPath
            fillLayer.frame = fullFrame
            fillLayer.fillColor = color(0.36 - progress * 0.04)
            fillLayer.strokeColor = nil
            fillLayer.add(
                animation(
                    keyPath: "transform.translation.x",
                    from: 0,
                    to: direction * tileWidth,
                    duration: duration,
                    timeOffset: offset
                ),
                forKey: "drift"
            )
            root.addSublayer(fillLayer)

            let crestLayer = CAShapeLayer()
            crestLayer.path = crestPath
            crestLayer.frame = fullFrame
            crestLayer.fillColor = nil
            crestLayer.strokeColor = color(0.48 - progress * 0.16)
            crestLayer.lineWidth = max(0.7, (1.2 - progress * 0.45) * scale)
            crestLayer.lineCap = .round
            crestLayer.add(
                animation(
                    keyPath: "transform.translation.x",
                    from: 0,
                    to: direction * tileWidth,
                    duration: duration,
                    timeOffset: offset
                ),
                forKey: "drift"
            )
            root.addSublayer(crestLayer)
        }
    }

    // MARK: - Flames

    private func buildFlames(root: CALayer, size: CGSize) {
        let scale = max(0.6, min(1.3, size.height / 620))
        let minSide = min(size.width, size.height)

        // Breathing glow.
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1.0, y: 1.0)
        let radius = minSide * 0.75
        glow.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 1.24)
        glow.position = CGPoint(x: size.width * 0.5, y: size.height * 1.02)
        glow.colors = [color(0.42), color(0)]
        glow.locations = [0, 1]
        glow.add(
            animation(
                keyPath: "opacity",
                from: 0.72,
                to: 1.0,
                duration: 2.3,
                autoreverses: true,
                timing: .easeInEaseOut
            ),
            forKey: "breathe"
        )
        root.addSublayer(glow)

        let count = 26
        let span = size.height * 0.92 + 80
        for index in 0..<count {
            let radius = CGFloat(1.0 + random(index, 11) * 2.2) * scale
            let shape = CAShapeLayer()
            shape.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
            shape.path = CGPath(
                ellipseIn: CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2),
                transform: nil
            )
            shape.fillColor = color(0.26 + random(index, 14) * 0.34)
            let baseX = size.width * CGFloat(random(index, 8))
            let sway = CGFloat((random(index, 15) - 0.5) * 60)
            let start = CGPoint(x: baseX, y: size.height + 10)
            let end = CGPoint(x: baseX + sway, y: size.height - span)
            shape.position = start

            let path = CGMutablePath()
            path.move(to: start)
            path.addCurve(
                to: CGPoint(x: baseX + sway, y: size.height * 0.5),
                control1: CGPoint(x: baseX + sway, y: size.height * 0.80),
                control2: CGPoint(x: baseX - sway * 0.6, y: size.height * 0.65)
            )
            path.addCurve(
                to: end,
                control1: CGPoint(x: baseX - sway, y: size.height * 0.30),
                control2: CGPoint(x: baseX + sway * 0.5, y: size.height * 0.15)
            )
            let duration = 5.5 + random(index, 7) * 5.5
            let rise = CAKeyframeAnimation(keyPath: "position")
            rise.path = path
            rise.duration = duration
            rise.repeatCount = .infinity
            rise.timingFunction = CAMediaTimingFunction(name: .linear)
            rise.timeOffset = random(index, 9) * duration
            shape.add(rise, forKey: "rise")

            let twinkle = animation(
                keyPath: "opacity",
                from: 0.35,
                to: 1.0,
                duration: 0.9 + random(index, 12) * 1.2,
                autoreverses: true,
                timeOffset: random(index, 13) * 1.5,
                timing: .easeInEaseOut
            )
            shape.add(twinkle, forKey: "twinkle")
            root.addSublayer(shape)
        }
    }

    // MARK: - Portal

    private func buildPortal(root: CALayer, size: CGSize) {
        let unit = min(size.width, size.height) * 0.42
        let center = CGPoint(x: size.width * 0.80, y: size.height * 0.25)
        let scale = max(0.65, min(1.25, min(size.width, size.height) / 620))

        for ring in 0..<6 {
            let radius = unit * CGFloat(0.25 + Double(ring) * 0.14)
            let shape = CAShapeLayer()
            shape.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
            shape.position = center
            shape.path = CGPath(
                ellipseIn: CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2),
                transform: nil
            )
            shape.fillColor = nil
            shape.strokeColor = color(0.46 - Double(ring) * 0.052)
            shape.lineWidth = max(0.7, (1.6 - Double(ring) * 0.14) * scale)
            shape.lineCap = .round
            if ring % 2 == 1 {
                shape.lineDashPattern = [5, 9]
            }
            let duration = 18 + Double(ring) * 4
            let direction: CGFloat = ring % 2 == 0 ? 1 : -1
            shape.add(
                animation(
                    keyPath: "transform.rotation.z",
                    from: 0,
                    to: direction * 2 * .pi,
                    duration: duration,
                    timeOffset: random(ring, 90) * duration
                ),
                forKey: "rotate"
            )
            root.addSublayer(shape)
        }

        for index in 0..<24 {
            let side = CGFloat(1.4 + random(index, 14) * 2.4) * scale
            let shape = CAShapeLayer()
            shape.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            shape.path = CGPath(
                ellipseIn: CGRect(x: 0, y: 0, width: side, height: side),
                transform: nil
            )
            shape.fillColor = color(0.28 + random(index, 17) * 0.36)

            let radius = unit * CGFloat(0.18 + random(index, 13) * 0.96)
            let orbitPath = CGPath(
                ellipseIn: CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                ),
                transform: nil
            )
            let duration = 8 + random(index, 12) * 14
            let orbit = CAKeyframeAnimation(keyPath: "position")
            orbit.path = orbitPath
            orbit.duration = duration
            orbit.repeatCount = .infinity
            orbit.timingFunction = CAMediaTimingFunction(name: .linear)
            orbit.timeOffset = random(index, 11) * duration
            shape.position = CGPoint(x: center.x + radius, y: center.y)
            shape.add(orbit, forKey: "orbit")

            let twinkle = animation(
                keyPath: "opacity",
                from: 0.42,
                to: 1.0,
                duration: 1.2 + random(index, 15) * 1.5,
                autoreverses: true,
                timeOffset: random(index, 16) * 1.5,
                timing: .easeInEaseOut
            )
            shape.add(twinkle, forKey: "twinkle")
            root.addSublayer(shape)
        }
    }

    // MARK: - Sakura

    private func buildSakura(root: CALayer, size: CGSize) {
        let scale = max(0.65, min(1.3, min(size.width, size.height) / 640))
        let fullFrame = CGRect(origin: .zero, size: size)

        for index in 0..<16 {
            let x = size.width * CGFloat(0.08 + random(index, 21) * 0.84)
            let y = size.height * CGFloat(0.10 + random(index, 22) * 0.76)
            let arm = CGFloat(2.2 + random(index, 25) * 3.0) * scale
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x - arm, y: y))
            path.addLine(to: CGPoint(x: x + arm, y: y))
            path.move(to: CGPoint(x: x, y: y - arm))
            path.addLine(to: CGPoint(x: x, y: y + arm))
            let shape = CAShapeLayer()
            shape.path = path
            shape.frame = fullFrame
            shape.fillColor = nil
            shape.strokeColor = color(0.42)
            shape.lineWidth = 0.75 * scale
            shape.lineCap = .round
            let duration = 1.4 + random(index, 23) * 2.0
            let twinkle = animation(
                keyPath: "opacity",
                from: 0.08,
                to: 0.75,
                duration: duration,
                autoreverses: true,
                timeOffset: random(index, 24) * duration,
                timing: .easeInEaseOut
            )
            shape.add(twinkle, forKey: "twinkle")
            root.addSublayer(shape)
        }

        let spanY = size.height + 60
        for index in 0..<28 {
            let speedY = CGFloat(16 + random(index, 31) * 28)
            let length = CGFloat(5 + random(index, 39) * 5.5) * scale
            let width = length * 0.52

            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: width * 0.5))
            path.addCurve(
                to: CGPoint(x: length, y: width * 0.5),
                control1: CGPoint(x: length * 0.22, y: 0),
                control2: CGPoint(x: length * 0.78, y: width * 0.15)
            )
            path.addLine(to: CGPoint(x: length * 0.84, y: width * 0.5))
            path.addCurve(
                to: CGPoint(x: 0, y: width * 0.5),
                control1: CGPoint(x: length * 0.78, y: width * 0.85),
                control2: CGPoint(x: length * 0.22, y: width)
            )
            path.closeSubpath()

            let layer = CAShapeLayer()
            layer.bounds = CGRect(x: 0, y: 0, width: length, height: width)
            layer.path = path
            layer.fillColor = color(0.30 + random(index, 40) * 0.32)

            let startX = size.width * CGFloat(random(index, 33))
            let endX = size.width * CGFloat(random(index, 41))
            let sway = min(70, size.width * 0.06)
            let start = CGPoint(x: startX, y: -width)
            let end = CGPoint(x: endX, y: size.height + width)
            layer.position = start

            let driftPath = CGMutablePath()
            driftPath.move(to: start)
            driftPath.addCurve(
                to: end,
                control1: CGPoint(x: startX + sway, y: size.height * 0.33),
                control2: CGPoint(x: endX - sway, y: size.height * 0.66)
            )
            let duration = CFTimeInterval(spanY / speedY)
            let fall = CAKeyframeAnimation(keyPath: "position")
            fall.path = driftPath
            fall.duration = duration
            fall.repeatCount = .infinity
            fall.timingFunction = CAMediaTimingFunction(name: .linear)
            fall.timeOffset = random(index, 35) * duration
            layer.add(fall, forKey: "fall")

            let spinDuration = 5 + random(index, 38) * 6
            let direction: CGFloat = index % 2 == 0 ? 1 : -1
            layer.add(
                animation(
                    keyPath: "transform.rotation.z",
                    from: 0,
                    to: direction * 2 * .pi,
                    duration: spinDuration,
                    timeOffset: random(index, 42) * spinDuration
                ),
                forKey: "spin"
            )
            root.addSublayer(layer)
        }
    }

    // MARK: - Gotham

    private func buildGotham(root: CALayer, size: CGSize) {
        let scale = max(0.6, min(1.3, size.height / 640))

        for index in 0..<4 {
            let width = size.width * CGFloat(0.60 + random(index, 73) * 0.40)
            let height = size.height * CGFloat(0.12 + random(index, 74) * 0.09)
            let fog = CAGradientLayer()
            fog.type = .radial
            fog.startPoint = CGPoint(x: 0.5, y: 0.5)
            fog.endPoint = CGPoint(x: 1.0, y: 1.0)
            fog.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            fog.position = CGPoint(x: -width * 0.5, y: size.height * CGFloat(0.56 + random(index, 72) * 0.34))
            fog.colors = [color(0.21), color(0)]
            fog.locations = [0, 1]
            let duration = 38 + Double(index) * 9
            fog.add(
                animation(
                    keyPath: "position.x",
                    from: -width * 0.5,
                    to: size.width + width * 0.5,
                    duration: duration,
                    timeOffset: random(index, 75) * duration
                ),
                forKey: "drift"
            )
            root.addSublayer(fog)
        }

        for index in 0..<48 {
            let length = CGFloat(7 + random(index, 64) * 11) * scale
            let drop = CAShapeLayer()
            drop.bounds = CGRect(x: 0, y: 0, width: length, height: length)
            let local = CGMutablePath()
            local.move(to: CGPoint(x: length * 0.85, y: 0))
            local.addLine(to: CGPoint(x: length * 0.85 - length * 0.24, y: length))
            drop.path = local
            drop.fillColor = nil
            drop.strokeColor = color(0.16 + random(index, 65) * 0.30)
            drop.lineWidth = CGFloat(0.7 + random(index, 66) * 0.6) * scale
            drop.lineCap = .round

            let startX = size.width * CGFloat(random(index, 63)) + 40
            let start = CGPoint(x: startX, y: -40)
            let end = CGPoint(x: startX - (size.height + 80) * 0.22, y: size.height + 40)
            let path = CGMutablePath()
            path.move(to: start)
            path.addLine(to: end)
            let duration = 0.85 + random(index, 62) * 0.75
            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path
            move.duration = duration
            move.repeatCount = .infinity
            move.timingFunction = CAMediaTimingFunction(name: .linear)
            move.timeOffset = random(index, 67) * duration
            drop.position = start
            drop.add(move, forKey: "rain")
            root.addSublayer(drop)
        }
    }

    // MARK: - Matrix

    private func buildMatrix(root: CALayer, size: CGSize) {
        let scale = max(0.65, min(1.25, min(size.width, size.height) / 620))
        let fontSize = 12.0 * scale
        let cellHeight = fontSize * 1.18
        let columnSpacing = 22 * scale
        let columnCount = min(Int(ceil(size.width / columnSpacing)), 44)
        let renderScale: CGFloat = 2
        let glyphPatterns = ThemeBackdropView.matrixGlyphStrokes

        for column in 0..<columnCount {
            let seed = column + 1
            let trailCount = 6 + Int(random(seed, 1) * 8)
            let heightPoints = CGFloat(trailCount) * cellHeight
            let pxWidth = max(1, Int(ceil(columnSpacing * renderScale)))
            let pxHeight = max(1, Int(ceil(heightPoints * renderScale)))
            guard let context = CGContext(
                data: nil,
                width: pxWidth,
                height: pxHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }

            context.scaleBy(x: renderScale, y: renderScale)
            context.translateBy(x: 0, y: heightPoints)
            context.scaleBy(x: 1, y: -1)
            context.setLineCap(.square)
            context.setLineWidth(max(0.95, fontSize * 0.10))

            let glyphWidth = fontSize * 0.62
            let glyphHeight = fontSize * 0.84
            for row in 0..<trailCount {
                let fade = row == 0 ? 1.0 : pow(1.0 - Double(row) / Double(trailCount), 1.7)
                if fade < 0.04 { continue }
                let glyphIndex = abs(Int(random(seed * 97 + row * 31, Double(row)) * Double(glyphPatterns.count))) % glyphPatterns.count
                let pattern = glyphPatterns[glyphIndex]
                let yCenter = heightPoints - cellHeight * 0.55 - CGFloat(row) * cellHeight
                let left = columnSpacing * 0.5 - glyphWidth * 0.5
                let top = yCenter - glyphHeight * 0.5
                let strokeColor: CGColor
                if row == 0 && isDark {
                    strokeColor = baseColor.withAlphaComponent(CGFloat(min(1, opacity * 1.55))).cgColor
                } else {
                    let factor = row == 0 ? 1.0 : fade * 0.86
                    strokeColor = baseColor.withAlphaComponent(CGFloat(min(1, max(0, opacity * factor)))).cgColor
                }
                context.setStrokeColor(strokeColor)
                context.beginPath()
                for segment in pattern {
                    context.move(to: CGPoint(
                        x: left + segment.0 * glyphWidth,
                        y: top + segment.1 * glyphHeight
                    ))
                    context.addLine(to: CGPoint(
                        x: left + segment.2 * glyphWidth,
                        y: top + segment.3 * glyphHeight
                    ))
                }
                context.strokePath()
            }

            guard let image = context.makeImage() else { continue }
            let strip = CALayer()
            strip.bounds = CGRect(x: 0, y: 0, width: columnSpacing, height: heightPoints)
            strip.anchorPoint = .zero
            strip.contents = image
            strip.contentsGravity = .resize
            strip.contentsScale = renderScale
            let x = columnSpacing * (CGFloat(column) + 0.5)
                + CGFloat((random(seed, 0) - 0.5) * Double(columnSpacing) * 0.22)
            strip.position = CGPoint(x: x - columnSpacing * 0.5, y: -heightPoints - 30)
            let span = Double(size.height) + Double(heightPoints) + 80
            let speed = (32 + random(seed, 2) * 68) * Double(scale)
            let duration = span / speed
            strip.add(
                animation(
                    keyPath: "position.y",
                    from: -heightPoints - 30,
                    to: size.height + 30,
                    duration: duration,
                    timeOffset: random(seed, 3) * duration
                ),
                forKey: "rain"
            )
            root.addSublayer(strip)
        }

        let scan = CAGradientLayer()
        scan.colors = [color(0), color(0.15), color(0)]
        scan.locations = [0, 0.5, 1]
        scan.startPoint = CGPoint(x: 0, y: 0)
        scan.endPoint = CGPoint(x: 0, y: 1)
        scan.bounds = CGRect(x: 0, y: 0, width: size.width, height: 36)
        scan.anchorPoint = .zero
        scan.position = CGPoint(x: 0, y: -36)
        let scanDuration = 14.0
        scan.add(
            animation(
                keyPath: "position.y",
                from: -36,
                to: size.height,
                duration: scanDuration,
                timeOffset: 5
            ),
            forKey: "sweep"
        )
        root.addSublayer(scan)
    }
}
