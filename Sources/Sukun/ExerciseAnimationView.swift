import SukunCore
import SwiftUI

/// Minimalist, low-cognitive-load vector posture animation tailored to each stretch.
/// Renders the shared cross-platform Lottie vector assets (`Resources/Motion/*.json`)
/// with smooth breath-synced or time-driven playback, horizontal mirroring for bilateral sides,
/// automatic Reduce Motion freezing at `reducedMotionFrame` (0.55), and graceful fallback to
/// procedural SwiftUI `Canvas` drawings if any Lottie asset is absent.
struct ExerciseAnimationView: View {
    let exerciseID: String
    let bodyRegion: BodyRegion
    let activeSide: ExerciseSide
    let isPaused: Bool
    var breathOpenness: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var accumulatedTime: TimeInterval = 0
    @State private var lastTickDate: Date?

    var body: some View {
        let motionAsset = MotionAssetCatalog.shared.asset(for: exerciseID)

        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isPaused || reduceMotion)) { context in
            let time = reduceMotion ? 0.4 : currentPhaseTime(for: context.date)
            Canvas { ctx, size in
                if let motionAsset {
                    drawLottieAsset(
                        ctx: &ctx,
                        size: size,
                        asset: motionAsset,
                        time: time
                    )
                } else {
                    drawProceduralScene(ctx: &ctx, size: size, time: time)
                }
            }
            .onChange(of: context.date) { _, newDate in
                if isPaused || reduceMotion {
                    lastTickDate = nil
                } else if let prev = lastTickDate {
                    accumulatedTime += min(0.1, max(0, newDate.timeIntervalSince(prev)))
                    lastTickDate = newDate
                } else {
                    lastTickDate = newDate
                }
            }
        }
        .onChange(of: isPaused) { _, paused in
            lastTickDate = (paused || reduceMotion) ? nil : Date()
        }
        .onChange(of: exerciseID) { _, _ in
            accumulatedTime = 0
            lastTickDate = reduceMotion ? nil : Date()
        }
        .accessibilityHidden(true)
    }

    private func currentPhaseTime(for date: Date) -> TimeInterval {
        if isPaused || reduceMotion { return accumulatedTime }
        if let lastTickDate {
            return accumulatedTime + min(0.1, max(0, date.timeIntervalSince(lastTickDate)))
        }
        return accumulatedTime
    }

    // MARK: - Shared Lottie Vector Renderer

    private func drawLottieAsset(
        ctx: inout GraphicsContext,
        size: CGSize,
        asset: LoadedMotionAsset,
        time: TimeInterval
    ) {
        let comp = asset.composition
        guard comp.width > 0, comp.height > 0 else { return }

        // Resolve normalized animation progress (0...1):
        // - Reduce Motion: pin to the canonical posture apex frame from manifest.json (0.55)
        // - Breath-synced overlay: map openness (0...1) cleanly across 0 -> reducedMotionFrame
        // - Standalone preview / walk / eye reset: smooth continuous cycle over the composition duration
        let normalizedProgress: Double
        if reduceMotion {
            normalizedProgress = asset.entry.reducedMotionFrame
        } else if let breathOpenness,
                  exerciseID != "eye-20-20-20",
                  exerciseID != "circulation-walk" {
            let apex = max(0.35, min(0.85, asset.entry.reducedMotionFrame))
            normalizedProgress = min(1.0, max(0.0, breathOpenness * apex))
        } else {
            let period = max(1.0, comp.durationSeconds)
            normalizedProgress = (time.truncatingRemainder(dividingBy: period)) / period
        }

        let frame = comp.frame(forNormalizedProgress: normalizedProgress)
        let scale = min(size.width / comp.width, size.height / comp.height)
        let drawWidth = comp.width * scale
        let drawHeight = comp.height * scale
        let offsetX = (size.width - drawWidth) * 0.5
        let offsetY = (size.height - drawHeight) * 0.5

        // Mirror horizontally for left-side phases of asymmetric stretches so guidance matches active side.
        let shouldMirrorX = activeSide == .left && isBilateralExercise(exerciseID)

        ctx.drawLayer { layerCtx in
            layerCtx.translateBy(x: offsetX, y: offsetY)
            layerCtx.scaleBy(x: scale, y: scale)
            if shouldMirrorX {
                layerCtx.translateBy(x: comp.width, y: 0)
                layerCtx.scaleBy(x: -1, y: 1)
            }

            let contrastBoost: Double = contrast == .increased ? 1.25 : 1.0

            // Sukun motion JSONs are authored in painter's order (index 0 = background, last = foreground accents).
            for layer in comp.layers {
                guard !layer.isHidden, layer.type == 4 else { continue }
                guard frame >= layer.inPoint && frame <= layer.outPoint else { continue }

                let layerOpacity = layer.transform.opacityFactor(at: frame)
                guard layerOpacity > 0.001 else { continue }

                var subCtx = layerCtx
                subCtx.concatenate(layer.transform.affineTransform(at: frame))
                drawShapeItems(
                    layer.shapes,
                    in: &subCtx,
                    frame: frame,
                    inheritedOpacity: layerOpacity,
                    contrastBoost: contrastBoost
                )
            }
        }
    }

    private func isBilateralExercise(_ id: String) -> Bool {
        switch id {
        case "lateral-neck-tilt",
             "wrist-median-glide",
             "seated-thoracic-twist",
             "hip-flexor-lunge",
             "seated-figure-four",
             "standing-quad-stretch":
            return true
        default:
            return false
        }
    }

    private func drawShapeItems(
        _ items: [LottieShapeItem],
        in ctx: inout GraphicsContext,
        frame: Double,
        inheritedOpacity: Double,
        contrastBoost: Double
    ) {
        // Apply group transform (if present) before evaluating geometry and paints.
        var groupTransform = CGAffineTransform.identity
        var groupOpacity = inheritedOpacity
        for item in items {
            if case .transform(let tr) = item {
                groupTransform = tr.affineTransform(at: frame)
                groupOpacity *= tr.opacityFactor(at: frame)
            }
        }

        var localCtx = ctx
        if !groupTransform.isIdentity {
            localCtx.concatenate(groupTransform)
        }

        var geometryPaths: [Path] = []
        var fills: [LottieFill] = []
        var strokes: [LottieStroke] = []

        for item in items {
            switch item {
            case .group(let nested):
                drawShapeItems(
                    nested,
                    in: &localCtx,
                    frame: frame,
                    inheritedOpacity: groupOpacity,
                    contrastBoost: contrastBoost
                )
            case .path(let bezier):
                geometryPaths.append(Path(bezier.makeCGPath()))
            case .ellipse(let position, let size):
                let p = position.point(at: frame)
                let s = size.point(at: frame)
                let rect = CGRect(x: p.x - s.x * 0.5, y: p.y - s.y * 0.5, width: s.x, height: s.y)
                geometryPaths.append(Path(ellipseIn: rect))
            case .rect(let position, let size, let cornerRadius):
                let p = position.point(at: frame)
                let s = size.point(at: frame)
                let r = min(min(s.x, s.y) * 0.5, max(0, CGFloat(cornerRadius.scalar(at: frame))))
                let rect = CGRect(x: p.x - s.x * 0.5, y: p.y - s.y * 0.5, width: s.x, height: s.y)
                geometryPaths.append(Path(roundedRect: rect, cornerRadius: r))
            case .fill(let fill):
                fills.append(fill)
            case .stroke(let stroke):
                strokes.append(stroke)
            case .transform, .unsupported:
                break
            }
        }

        guard !geometryPaths.isEmpty else { return }

        for fill in fills {
            let rgba = fill.resolvedColor(at: frame, inheritedOpacity: groupOpacity)
            let boostedAlpha = min(1.0, rgba.a * contrastBoost)
            guard boostedAlpha > 0.001 else { continue }
            let color = Color(.sRGB, red: rgba.r, green: rgba.g, blue: rgba.b, opacity: boostedAlpha)
            for path in geometryPaths {
                localCtx.fill(path, with: .color(color))
            }
        }

        for stroke in strokes {
            let rgba = stroke.resolvedColor(at: frame, inheritedOpacity: groupOpacity)
            let boostedAlpha = min(1.0, rgba.a * contrastBoost)
            let width = max(0.5, CGFloat(stroke.width.scalar(at: frame, defaultValue: 2.0)))
            guard boostedAlpha > 0.001 else { continue }
            let color = Color(.sRGB, red: rgba.r, green: rgba.g, blue: rgba.b, opacity: boostedAlpha)
            let style = StrokeStyle(
                lineWidth: contrast == .increased ? width * 1.15 : width,
                lineCap: stroke.cgLineCap,
                lineJoin: stroke.cgLineJoin
            )
            for path in geometryPaths {
                localCtx.stroke(path, with: .color(color), style: style)
            }
        }
    }

    // MARK: - Procedural Fallback Renderer

    /// Smooth 0 -> 1 -> 0 oscillation over a calm 4.2-second cycle (fallback when not breath-synced).
    private func wave(time: TimeInterval, period: Double = 4.2) -> Double {
        0.5 - 0.5 * cos(2.0 * .pi * time / period)
    }

    private func drawProceduralScene(ctx: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let w = size.width
        let h = size.height
        let cx = w * 0.5
        let cy = h * 0.5
        let strokeColor = Color.white.opacity(0.92)
        let subtleColor = Color.white.opacity(0.32)
        let accent = Color.orange

        let p = reduceMotion ? 0.55 : (breathOpenness ?? wave(time: time))

        switch exerciseID {
        case "chin-tucks":
            drawChinTuck(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "lateral-neck-tilt":
            drawLateralNeckTilt(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, side: activeSide, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "scapular-retractions":
            drawScapularRetraction(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "thoracic-chest-opener":
            drawChestOpener(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "wrist-median-glide":
            drawWristGlide(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, side: activeSide, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "seated-thoracic-twist":
            drawThoracicTwist(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, side: activeSide, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "standing-lumbar-extension":
            drawLumbarExtension(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "hip-flexor-lunge":
            drawHipFlexorLunge(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, side: activeSide, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "seated-figure-four":
            drawFigureFour(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, side: activeSide, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "calf-raise-ankle-pump":
            drawCalfRaise(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "standing-quad-stretch":
            drawQuadStretch(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, side: activeSide, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "eye-20-20-20":
            drawEyeReset(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, time: time, stroke: strokeColor, subtle: subtleColor, accent: accent)
        case "circulation-walk":
            drawWalking(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, time: time, stroke: strokeColor, subtle: subtleColor, accent: accent)
        default:
            drawChestOpener(ctx: &ctx, cx: cx, cy: cy, scale: min(w, h) / 180.0, p: p, stroke: strokeColor, subtle: subtleColor, accent: accent)
        }
    }

    // MARK: - Drawing Primitives

    private func strokeStyle(width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    private func drawTargetGlow(ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, accent: Color, intensity: Double = 0.55) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let grad = Gradient(colors: [
            accent.opacity(intensity),
            accent.opacity(intensity * 0.25),
            .clear
        ])
        ctx.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(grad, center: center, startRadius: 2, endRadius: radius)
        )
    }

    private func drawArrow(ctx: inout GraphicsContext, from start: CGPoint, to end: CGPoint, color: Color, lineWidth: CGFloat = 2.6) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        ctx.stroke(path, with: .color(color), style: strokeStyle(width: lineWidth))

        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLen: CGFloat = lineWidth * 3.0
        let left = CGPoint(
            x: end.x - headLen * cos(angle - .pi / 6),
            y: end.y - headLen * sin(angle - .pi / 6)
        )
        let right = CGPoint(
            x: end.x - headLen * cos(angle + .pi / 6),
            y: end.y - headLen * sin(angle + .pi / 6)
        )
        var head = Path()
        head.move(to: left)
        head.addLine(to: end)
        head.addLine(to: right)
        ctx.stroke(head, with: .color(color), style: strokeStyle(width: lineWidth))
    }

    private func drawCurvedArrow(
        ctx: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        startDeg: Double,
        endDeg: Double,
        clockwise: Bool,
        color: Color,
        lineWidth: CGFloat = 2.5
    ) {
        var arc = Path()
        arc.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(startDeg),
            endAngle: .degrees(endDeg),
            clockwise: clockwise
        )
        ctx.stroke(arc, with: .color(color), style: strokeStyle(width: lineWidth))

        let endRad = endDeg * .pi / 180.0
        let endPt = CGPoint(x: center.x + radius * cos(endRad), y: center.y + radius * sin(endRad))
        let tangentAngle = endRad + (clockwise ? -.pi / 2.0 : .pi / 2.0)
        let headLen: CGFloat = lineWidth * 2.8
        let p1 = CGPoint(
            x: endPt.x - headLen * cos(tangentAngle - .pi / 6),
            y: endPt.y - headLen * sin(tangentAngle - .pi / 6)
        )
        let p2 = CGPoint(
            x: endPt.x - headLen * cos(tangentAngle + .pi / 6),
            y: endPt.y - headLen * sin(tangentAngle + .pi / 6)
        )
        var head = Path()
        head.move(to: p1)
        head.addLine(to: endPt)
        head.addLine(to: p2)
        ctx.stroke(head, with: .color(color), style: strokeStyle(width: lineWidth))
    }

    // MARK: - Specific Exercise Figures (Procedural Fallback)

    private func drawChinTuck(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, stroke: Color, subtle: Color, accent: Color) {
        let glide = CGFloat(1.0 - p) * 14 * s - 4 * s
        let neckBase = CGPoint(x: cx - 6 * s, y: cy + 16 * s)
        let headCenter = CGPoint(x: cx + glide, y: cy - 22 * s)

        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx - 10 * s, y: cy - 2 * s), radius: 26 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        var ghost = Path()
        ghost.addEllipse(in: CGRect(x: cx + 10 * s - 19 * s, y: cy - 22 * s - 21 * s, width: 38 * s, height: 42 * s))
        ctx.stroke(ghost, with: .color(subtle), style: StrokeStyle(lineWidth: 1.5 * s, dash: [3 * s, 3 * s]))

        var body = Path()
        body.move(to: CGPoint(x: cx - 26 * s, y: cy + 54 * s))
        body.addQuadCurve(to: CGPoint(x: neckBase.x - 10 * s, y: neckBase.y), control: CGPoint(x: cx - 24 * s, y: cy + 26 * s))
        body.move(to: CGPoint(x: cx + 18 * s, y: cy + 54 * s))
        body.addQuadCurve(to: CGPoint(x: neckBase.x + 8 * s, y: neckBase.y), control: CGPoint(x: cx + 16 * s, y: cy + 26 * s))
        body.move(to: CGPoint(x: neckBase.x - 6 * s, y: neckBase.y))
        body.addLine(to: CGPoint(x: headCenter.x - 6 * s, y: headCenter.y + 18 * s))
        body.move(to: CGPoint(x: neckBase.x + 6 * s, y: neckBase.y))
        body.addLine(to: CGPoint(x: headCenter.x + 6 * s, y: headCenter.y + 18 * s))
        ctx.stroke(body, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: headCenter.x - 19 * s, y: headCenter.y - 21 * s, width: 38 * s, height: 42 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        var nose = Path()
        nose.move(to: CGPoint(x: headCenter.x + 19 * s, y: headCenter.y - 4 * s))
        nose.addLine(to: CGPoint(x: headCenter.x + 25 * s, y: headCenter.y + 3 * s))
        nose.addLine(to: CGPoint(x: headCenter.x + 18 * s, y: headCenter.y + 7 * s))
        ctx.stroke(nose, with: .color(stroke), style: strokeStyle(width: 2.6 * s))

        drawArrow(
            ctx: &ctx,
            from: CGPoint(x: headCenter.x + 36 * s, y: headCenter.y + 14 * s),
            to: CGPoint(x: headCenter.x + 14 * s, y: headCenter.y + 14 * s),
            color: accent.opacity(0.95),
            lineWidth: 2.8 * s
        )
    }

    private func drawLateralNeckTilt(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, side: ExerciseSide, stroke: Color, subtle: Color, accent: Color) {
        let dir: CGFloat = (side == .left) ? -1.0 : 1.0
        let angleDeg = (side == .transition ? 0.0 : Double(dir) * (8.0 + 18.0 * p))
        let rad = angleDeg * .pi / 180.0

        let glowX = cx - dir * 16 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: glowX, y: cy - 4 * s), radius: 26 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        var torso = Path()
        torso.move(to: CGPoint(x: cx - 34 * s, y: cy + 54 * s))
        torso.addLine(to: CGPoint(x: cx - 42 * s, y: cy + 18 * s))
        torso.addQuadCurve(to: CGPoint(x: cx + 42 * s, y: cy + 18 * s), control: CGPoint(x: cx, y: cy + 8 * s))
        torso.addLine(to: CGPoint(x: cx + 34 * s, y: cy + 54 * s))
        ctx.stroke(torso, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        var centerGuide = Path()
        centerGuide.move(to: CGPoint(x: cx, y: cy + 10 * s))
        centerGuide.addLine(to: CGPoint(x: cx, y: cy - 54 * s))
        ctx.stroke(centerGuide, with: .color(subtle), style: StrokeStyle(lineWidth: 1.5 * s, dash: [3 * s, 4 * s]))

        let pivot = CGPoint(x: cx, y: cy + 8 * s)
        let headOffset = CGPoint(x: sin(rad) * 34 * s, y: -cos(rad) * 34 * s)
        let headCenter = CGPoint(x: pivot.x + headOffset.x, y: pivot.y + headOffset.y)

        var neck = Path()
        neck.move(to: pivot)
        neck.addLine(to: headCenter)
        ctx.stroke(neck, with: .color(stroke), style: strokeStyle(width: 7 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: headCenter.x - 19 * s, y: headCenter.y - 21 * s, width: 38 * s, height: 42 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        if side != .transition {
            let startDeg = -90.0 + Double(dir) * 8.0
            let endDeg = -90.0 + Double(dir) * 42.0
            drawCurvedArrow(
                ctx: &ctx,
                center: pivot,
                radius: 62 * s,
                startDeg: startDeg,
                endDeg: endDeg,
                clockwise: dir < 0,
                color: accent.opacity(0.95),
                lineWidth: 2.6 * s
            )
        }
    }

    private func drawScapularRetraction(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, stroke: Color, subtle: Color, accent: Color) {
        let squeeze = CGFloat(p) * 10 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx, y: cy + 6 * s), radius: 34 * s, accent: accent, intensity: 0.4 + 0.3 * p)

        var head = Path()
        head.addEllipse(in: CGRect(x: cx - 15 * s, y: cy - 54 * s, width: 30 * s, height: 32 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        var torso = Path()
        torso.move(to: CGPoint(x: cx - 28 * s, y: cy + 54 * s))
        torso.addLine(to: CGPoint(x: cx - 34 * s, y: cy - 10 * s))
        torso.addQuadCurve(to: CGPoint(x: cx + 34 * s, y: cy - 10 * s), control: CGPoint(x: cx, y: cy - 20 * s))
        torso.addLine(to: CGPoint(x: cx + 28 * s, y: cy + 54 * s))
        ctx.stroke(torso, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        var blades = Path()
        let leftBladeX = cx - 18 * s + squeeze * 0.65
        let rightBladeX = cx + 18 * s - squeeze * 0.65
        let bladeY = cy + 6 * s + squeeze * 0.25
        blades.move(to: CGPoint(x: leftBladeX - 6 * s, y: bladeY - 12 * s))
        blades.addLine(to: CGPoint(x: leftBladeX, y: bladeY + 10 * s))
        blades.move(to: CGPoint(x: rightBladeX + 6 * s, y: bladeY - 12 * s))
        blades.addLine(to: CGPoint(x: rightBladeX, y: bladeY + 10 * s))
        ctx.stroke(blades, with: .color(accent.opacity(0.85)), style: strokeStyle(width: 2.4 * s))

        var arms = Path()
        arms.move(to: CGPoint(x: cx - 34 * s, y: cy - 8 * s))
        arms.addLine(to: CGPoint(x: cx - 44 * s + squeeze * 0.5, y: cy + 20 * s))
        arms.addLine(to: CGPoint(x: cx - 54 * s + squeeze * 0.4, y: cy + 12 * s))

        arms.move(to: CGPoint(x: cx + 34 * s, y: cy - 8 * s))
        arms.addLine(to: CGPoint(x: cx + 44 * s - squeeze * 0.5, y: cy + 20 * s))
        arms.addLine(to: CGPoint(x: cx + 54 * s - squeeze * 0.4, y: cy + 12 * s))
        ctx.stroke(arms, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        drawArrow(ctx: &ctx, from: CGPoint(x: cx - 28 * s, y: cy + 6 * s), to: CGPoint(x: cx - 10 * s, y: cy + 9 * s), color: accent, lineWidth: 2.4 * s)
        drawArrow(ctx: &ctx, from: CGPoint(x: cx + 28 * s, y: cy + 6 * s), to: CGPoint(x: cx + 10 * s, y: cy + 9 * s), color: accent, lineWidth: 2.4 * s)
    }

    private func drawChestOpener(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, stroke: Color, subtle: Color, accent: Color) {
        let open = CGFloat(p) * 14 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx, y: cy - 2 * s), radius: 34 * s + open * 0.5, accent: accent, intensity: 0.4 + 0.3 * p)

        var sternum = Path()
        sternum.addEllipse(in: CGRect(x: cx - (14 * s + open * 0.6), y: cy - (14 * s + open * 0.4), width: 28 * s + open * 1.2, height: 24 * s + open * 0.8))
        ctx.stroke(sternum, with: .color(accent.opacity(0.45)), style: StrokeStyle(lineWidth: 1.6 * s, dash: [4 * s, 3 * s]))

        var head = Path()
        head.addEllipse(in: CGRect(x: cx - 15 * s, y: cy - 54 * s, width: 30 * s, height: 32 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        var torso = Path()
        torso.move(to: CGPoint(x: cx - 26 * s, y: cy + 54 * s))
        torso.addLine(to: CGPoint(x: cx - 32 * s, y: cy - 12 * s))
        torso.addQuadCurve(to: CGPoint(x: cx + 32 * s, y: cy - 12 * s), control: CGPoint(x: cx, y: cy - 20 * s))
        torso.addLine(to: CGPoint(x: cx + 26 * s, y: cy + 54 * s))
        ctx.stroke(torso, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        var arms = Path()
        arms.move(to: CGPoint(x: cx - 32 * s, y: cy - 10 * s))
        arms.addQuadCurve(to: CGPoint(x: cx - 50 * s - open, y: cy + 26 * s), control: CGPoint(x: cx - 52 * s, y: cy + 2 * s))
        arms.move(to: CGPoint(x: cx + 32 * s, y: cy - 10 * s))
        arms.addQuadCurve(to: CGPoint(x: cx + 50 * s + open, y: cy + 26 * s), control: CGPoint(x: cx + 52 * s, y: cy + 2 * s))
        ctx.stroke(arms, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        drawArrow(ctx: &ctx, from: CGPoint(x: cx - 12 * s, y: cy + 2 * s), to: CGPoint(x: cx - 32 * s - open * 0.4, y: cy - 4 * s), color: accent, lineWidth: 2.4 * s)
        drawArrow(ctx: &ctx, from: CGPoint(x: cx + 12 * s, y: cy + 2 * s), to: CGPoint(x: cx + 32 * s + open * 0.4, y: cy - 4 * s), color: accent, lineWidth: 2.4 * s)
    }

    private func drawWristGlide(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, side: ExerciseSide, stroke: Color, subtle: Color, accent: Color) {
        let dir: CGFloat = (side == .left) ? -1.0 : 1.0
        let wristCenter = CGPoint(x: cx + dir * 10 * s, y: cy + 8 * s)
        drawTargetGlow(ctx: &ctx, center: wristCenter, radius: 28 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        let elbow = CGPoint(x: cx - dir * 56 * s, y: cy + 24 * s)
        var forearm = Path()
        forearm.move(to: elbow)
        forearm.addLine(to: wristCenter)
        ctx.stroke(forearm, with: .color(stroke), style: strokeStyle(width: 4.5 * s))

        let extendAngle = Double(dir) * (-10.0 - 48.0 * p) * .pi / 180.0
        let spread = 0.16 + 0.12 * p
        for idx in -2...2 {
            let fingerAngle = extendAngle + Double(idx) * spread - (dir > 0 ? .pi * 0.12 : .pi * 0.88)
            let len: CGFloat = (idx == -2 || idx == 2) ? 32 * s : 40 * s
            let tip = CGPoint(
                x: wristCenter.x + len * cos(fingerAngle),
                y: wristCenter.y + len * sin(fingerAngle)
            )
            var finger = Path()
            finger.move(to: wristCenter)
            finger.addLine(to: tip)
            ctx.stroke(finger, with: .color(stroke), style: strokeStyle(width: 2.6 * s))
        }

        drawCurvedArrow(
            ctx: &ctx,
            center: wristCenter,
            radius: 48 * s,
            startDeg: dir > 0 ? -15 : -165,
            endDeg: dir > 0 ? -75 : -105,
            clockwise: dir > 0,
            color: accent,
            lineWidth: 2.5 * s
        )
    }

    private func drawThoracicTwist(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, side: ExerciseSide, stroke: Color, subtle: Color, accent: Color) {
        let dir: CGFloat = (side == .left) ? -1.0 : 1.0
        let twist = CGFloat(p) * dir * 18 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx, y: cy + 2 * s), radius: 30 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        var legs = Path()
        legs.move(to: CGPoint(x: cx - 24 * s, y: cy + 48 * s))
        legs.addLine(to: CGPoint(x: cx - 26 * s, y: cy + 26 * s))
        legs.addLine(to: CGPoint(x: cx + 26 * s, y: cy + 26 * s))
        legs.addLine(to: CGPoint(x: cx + 24 * s, y: cy + 48 * s))
        ctx.stroke(legs, with: .color(subtle), style: strokeStyle(width: 3.0 * s))

        var spine = Path()
        spine.move(to: CGPoint(x: cx, y: cy + 26 * s))
        spine.addLine(to: CGPoint(x: cx + twist * 0.2, y: cy - 16 * s))
        ctx.stroke(spine, with: .color(stroke), style: strokeStyle(width: 3.4 * s))

        let leftShoulder = CGPoint(x: cx - 34 * s + twist * 0.7, y: cy - 12 * s - twist * 0.18)
        let rightShoulder = CGPoint(x: cx + 34 * s + twist * 0.7, y: cy - 12 * s + twist * 0.18)
        var shoulders = Path()
        shoulders.move(to: leftShoulder)
        shoulders.addLine(to: rightShoulder)
        ctx.stroke(shoulders, with: .color(stroke), style: strokeStyle(width: 3.6 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: cx + twist * 0.45 - 15 * s, y: cy - 52 * s, width: 30 * s, height: 32 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        if side != .transition {
            drawCurvedArrow(
                ctx: &ctx,
                center: CGPoint(x: cx, y: cy - 8 * s),
                radius: 46 * s,
                startDeg: dir > 0 ? 150 : 30,
                endDeg: dir > 0 ? 45 : 135,
                clockwise: dir > 0,
                color: accent,
                lineWidth: 2.5 * s
            )
        }
    }

    private func drawLumbarExtension(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, stroke: Color, subtle: Color, accent: Color) {
        let lean = CGFloat(p) * 18 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx - 4 * s, y: cy + 8 * s), radius: 28 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        let pelvis = CGPoint(x: cx + 2 * s, y: cy + 12 * s)
        var legs = Path()
        legs.move(to: CGPoint(x: cx - 2 * s, y: cy + 62 * s))
        legs.addLine(to: pelvis)
        ctx.stroke(legs, with: .color(stroke), style: strokeStyle(width: 3.6 * s))

        let shoulder = CGPoint(x: cx - lean, y: cy - 26 * s)
        var spine = Path()
        spine.move(to: pelvis)
        spine.addQuadCurve(to: shoulder, control: CGPoint(x: cx + 6 * s, y: cy - 8 * s))
        ctx.stroke(spine, with: .color(stroke), style: strokeStyle(width: 3.6 * s))

        var arm = Path()
        arm.move(to: shoulder)
        arm.addLine(to: CGPoint(x: cx - 10 * s, y: cy - 2 * s))
        arm.addLine(to: CGPoint(x: pelvis.x - 4 * s, y: pelvis.y - 2 * s))
        ctx.stroke(arm, with: .color(stroke), style: strokeStyle(width: 2.6 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: shoulder.x - 14 * s - lean * 0.2, y: shoulder.y - 28 * s, width: 26 * s, height: 28 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        drawCurvedArrow(
            ctx: &ctx,
            center: pelvis,
            radius: 56 * s,
            startDeg: -95,
            endDeg: -135,
            clockwise: true,
            color: accent,
            lineWidth: 2.5 * s
        )
    }

    private func drawHipFlexorLunge(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, side: ExerciseSide, stroke: Color, subtle: Color, accent: Color) {
        let dir: CGFloat = (side == .left) ? -1.0 : 1.0
        let shift = CGFloat(p) * 14 * s * dir
        let hip = CGPoint(x: cx + shift, y: cy + 12 * s)
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: hip.x - dir * 6 * s, y: hip.y + 4 * s), radius: 26 * s, accent: accent, intensity: 0.48 + 0.25 * p)

        let frontFoot = CGPoint(x: cx + dir * 34 * s, y: cy + 60 * s)
        let frontKnee = CGPoint(x: cx + dir * 32 * s + shift * 0.4, y: cy + 34 * s)
        let backFoot = CGPoint(x: cx - dir * 38 * s, y: cy + 60 * s)

        var legs = Path()
        legs.move(to: hip)
        legs.addLine(to: frontKnee)
        legs.addLine(to: frontFoot)
        legs.move(to: hip)
        legs.addLine(to: backFoot)
        ctx.stroke(legs, with: .color(stroke), style: strokeStyle(width: 3.4 * s))

        let shoulder = CGPoint(x: hip.x, y: cy - 26 * s)
        var torso = Path()
        torso.move(to: hip)
        torso.addLine(to: shoulder)
        ctx.stroke(torso, with: .color(stroke), style: strokeStyle(width: 3.4 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: shoulder.x - 13 * s, y: shoulder.y - 28 * s, width: 26 * s, height: 28 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        if side != .transition {
            drawArrow(
                ctx: &ctx,
                from: CGPoint(x: cx - dir * 16 * s, y: cy + 10 * s),
                to: CGPoint(x: cx + dir * 16 * s, y: cy + 10 * s),
                color: accent,
                lineWidth: 2.6 * s
            )
        }
    }

    private func drawFigureFour(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, side: ExerciseSide, stroke: Color, subtle: Color, accent: Color) {
        let dir: CGFloat = (side == .left) ? -1.0 : 1.0
        let hinge = CGFloat(p) * 14 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx + dir * 18 * s, y: cy + 20 * s), radius: 28 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        let standKnee = CGPoint(x: cx - dir * 18 * s, y: cy + 22 * s)
        var legs = Path()
        legs.move(to: CGPoint(x: cx - dir * 18 * s, y: cy + 58 * s))
        legs.addLine(to: standKnee)
        legs.addLine(to: CGPoint(x: cx + dir * 18 * s, y: cy + 22 * s))
        legs.move(to: standKnee)
        legs.addLine(to: CGPoint(x: cx + dir * 32 * s, y: cy + 30 * s))
        legs.addLine(to: CGPoint(x: cx + dir * 18 * s, y: cy + 22 * s))
        ctx.stroke(legs, with: .color(stroke), style: strokeStyle(width: 3.2 * s))

        let torsoTop = CGPoint(x: cx, y: cy - 22 * s + hinge)
        var torso = Path()
        torso.move(to: CGPoint(x: cx, y: cy + 16 * s))
        torso.addLine(to: torsoTop)
        ctx.stroke(torso, with: .color(stroke), style: strokeStyle(width: 3.4 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: torsoTop.x - 14 * s, y: torsoTop.y - 28 * s, width: 28 * s, height: 28 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        if side != .transition {
            drawArrow(
                ctx: &ctx,
                from: CGPoint(x: cx + dir * 38 * s, y: cy - 10 * s),
                to: CGPoint(x: cx + dir * 38 * s, y: cy + 14 * s),
                color: accent,
                lineWidth: 2.5 * s
            )
        }
    }

    private func drawCalfRaise(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, stroke: Color, subtle: Color, accent: Color) {
        let lift = CGFloat(p) * 18 * s
        let floorY = cy + 56 * s
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx - 4 * s, y: cy + 26 * s), radius: 26 * s, accent: accent, intensity: 0.45 + 0.3 * p)

        var floor = Path()
        floor.move(to: CGPoint(x: cx - 50 * s, y: floorY))
        floor.addLine(to: CGPoint(x: cx + 50 * s, y: floorY))
        ctx.stroke(floor, with: .color(subtle), style: strokeStyle(width: 2.0 * s))

        let toe = CGPoint(x: cx + 22 * s, y: floorY - 2 * s)
        let ankle = CGPoint(x: cx - 8 * s, y: floorY - 12 * s - lift)
        let heel = CGPoint(x: cx - 18 * s, y: floorY - 2 * s - lift)
        let knee = CGPoint(x: cx - 6 * s, y: cy - 28 * s - lift * 0.85)

        var leg = Path()
        leg.move(to: CGPoint(x: knee.x, y: knee.y - 22 * s))
        leg.addLine(to: knee)
        leg.addLine(to: ankle)
        leg.addLine(to: heel)
        leg.addLine(to: toe)
        leg.addLine(to: ankle)
        ctx.stroke(leg, with: .color(stroke), style: strokeStyle(width: 3.6 * s))

        drawArrow(
            ctx: &ctx,
            from: CGPoint(x: cx - 36 * s, y: floorY - 4 * s),
            to: CGPoint(x: cx - 36 * s, y: floorY - 34 * s),
            color: accent,
            lineWidth: 2.6 * s
        )
    }

    private func drawQuadStretch(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, p: Double, side: ExerciseSide, stroke: Color, subtle: Color, accent: Color) {
        let dir: CGFloat = (side == .left) ? -1.0 : 1.0
        let pull = CGFloat(p) * 10 * s
        let hip = CGPoint(x: cx, y: cy + 8 * s)
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx - dir * 10 * s, y: cy + 28 * s), radius: 24 * s, accent: accent, intensity: 0.45 + 0.25 * p)

        var legs = Path()
        legs.move(to: hip)
        legs.addLine(to: CGPoint(x: cx + dir * 4 * s, y: cy + 62 * s))

        let bentKnee = CGPoint(x: cx - dir * 4 * s, y: cy + 38 * s)
        let ankle = CGPoint(x: cx - dir * (26 * s - pull * 0.5), y: cy + 24 * s - pull * 0.7)
        legs.move(to: hip)
        legs.addLine(to: bentKnee)
        legs.addLine(to: ankle)
        ctx.stroke(legs, with: .color(stroke), style: strokeStyle(width: 3.4 * s))

        let shoulder = CGPoint(x: cx, y: cy - 28 * s)
        var upper = Path()
        upper.move(to: hip)
        upper.addLine(to: shoulder)
        upper.move(to: shoulder)
        upper.addLine(to: CGPoint(x: cx - dir * 18 * s, y: cy))
        upper.addLine(to: ankle)
        ctx.stroke(upper, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: shoulder.x - 13 * s, y: shoulder.y - 28 * s, width: 26 * s, height: 28 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        if side != .transition {
            drawCurvedArrow(
                ctx: &ctx,
                center: bentKnee,
                radius: 36 * s,
                startDeg: dir > 0 ? 180 : 0,
                endDeg: dir > 0 ? 235 : -55,
                clockwise: dir < 0,
                color: accent,
                lineWidth: 2.4 * s
            )
        }
    }

    private func drawEyeReset(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, time: TimeInterval, stroke: Color, subtle: Color, accent: Color) {
        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx, y: cy - 4 * s), radius: 42 * s, accent: accent, intensity: 0.35)

        var horizon = Path()
        horizon.move(to: CGPoint(x: cx - 54 * s, y: cy + 28 * s))
        horizon.addLine(to: CGPoint(x: cx - 22 * s, y: cy + 8 * s))
        horizon.addLine(to: CGPoint(x: cx - 4 * s, y: cy + 20 * s))
        horizon.addLine(to: CGPoint(x: cx + 24 * s, y: cy + 2 * s))
        horizon.addLine(to: CGPoint(x: cx + 54 * s, y: cy + 28 * s))
        ctx.stroke(horizon, with: .color(subtle), style: strokeStyle(width: 2.0 * s))

        let cycle = time.truncatingRemainder(dividingBy: 3.5)
        let blinkAmount: CGFloat
        if !reduceMotion && cycle > 2.8 && cycle < 3.4 {
            let b = (cycle - 2.8) / 0.6
            blinkAmount = CGFloat(sin(b * .pi))
        } else {
            blinkAmount = 0
        }

        let eyeOffset: CGFloat = 24 * s
        let openHeight = max(2.0 * s, (1.0 - blinkAmount) * 16 * s)
        for sign in [-1.0, 1.0] {
            let ex = cx + CGFloat(sign) * eyeOffset
            let ey = cy - 20 * s
            var eye = Path()
            eye.move(to: CGPoint(x: ex - 16 * s, y: ey))
            eye.addQuadCurve(to: CGPoint(x: ex + 16 * s, y: ey), control: CGPoint(x: ex, y: ey - openHeight))
            eye.addQuadCurve(to: CGPoint(x: ex - 16 * s, y: ey), control: CGPoint(x: ex, y: ey + openHeight))
            ctx.stroke(eye, with: .color(stroke), style: strokeStyle(width: 2.6 * s))

            if blinkAmount < 0.75 {
                let irisR = (5.0 * s) * (1.0 - blinkAmount * 0.6)
                var iris = Path()
                iris.addEllipse(in: CGRect(x: ex - irisR, y: ey - irisR, width: irisR * 2, height: irisR * 2))
                ctx.fill(iris, with: .color(accent.opacity(0.85)))
            }
        }
    }

    private func drawWalking(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale s: CGFloat, time: TimeInterval, stroke: Color, subtle: Color, accent: Color) {
        let stride = reduceMotion ? 14 * s : CGFloat(sin(time * 3.4)) * 22 * s
        let bob = reduceMotion ? 2 * s : CGFloat(abs(cos(time * 3.4))) * 4 * s
        let hip = CGPoint(x: cx, y: cy + 8 * s - bob)
        let shoulder = CGPoint(x: cx + 4 * s, y: cy - 26 * s - bob)

        drawTargetGlow(ctx: &ctx, center: CGPoint(x: cx, y: cy + 16 * s), radius: 34 * s, accent: accent, intensity: 0.35)

        var pathLine = Path()
        pathLine.move(to: CGPoint(x: cx - 54 * s, y: cy + 60 * s))
        pathLine.addLine(to: CGPoint(x: cx + 54 * s, y: cy + 60 * s))
        ctx.stroke(pathLine, with: .color(subtle), style: strokeStyle(width: 2.0 * s))

        var figure = Path()
        figure.move(to: hip)
        figure.addLine(to: CGPoint(x: cx + stride, y: cy + 58 * s))
        figure.move(to: hip)
        figure.addLine(to: CGPoint(x: cx - stride, y: cy + 58 * s))

        figure.move(to: hip)
        figure.addLine(to: shoulder)
        figure.move(to: shoulder)
        figure.addLine(to: CGPoint(x: cx - stride * 0.75, y: cy + 6 * s - bob))
        figure.move(to: shoulder)
        figure.addLine(to: CGPoint(x: cx + stride * 0.75, y: cy + 6 * s - bob))
        ctx.stroke(figure, with: .color(stroke), style: strokeStyle(width: 3.4 * s))

        var head = Path()
        head.addEllipse(in: CGRect(x: shoulder.x - 13 * s, y: shoulder.y - 28 * s, width: 26 * s, height: 28 * s))
        ctx.fill(head, with: .color(.white.opacity(0.08)))
        ctx.stroke(head, with: .color(stroke), style: strokeStyle(width: 3.0 * s))

        drawArrow(ctx: &ctx, from: CGPoint(x: cx + 28 * s, y: cy - 18 * s), to: CGPoint(x: cx + 52 * s, y: cy - 18 * s), color: accent, lineWidth: 2.4 * s)
    }
}
