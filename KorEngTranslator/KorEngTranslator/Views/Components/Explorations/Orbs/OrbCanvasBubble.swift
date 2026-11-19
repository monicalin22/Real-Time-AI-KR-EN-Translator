// MARK: - Orb exploration: “Canvas” (Sep 29, 2026)
//
// One of the six candidates from the “New Siri” orb exploration, restored on Nov 18, 2026 from the
// session that generated it (its scratch copy was gone). Its types were renamed from SiriGlass… to
// OrbCanvas… so it can sit next to the shipped SiriGlassBubble. Shown by the ORB dropdown in the live
// screen's debug panel on the explorations branch. Debug builds only.

#if DEBUG
import SwiftUI

// MARK: - Siri Glass Bubble (procedural Canvas variant)
//
// A warm, translucent glass marble in the app's coral / amber / peach palette with the
// look and motion language of Apple's 2026 Siri orb: a bright specular "lens" band across
// the middle, a crisp rim light with warm/amber dispersion, a frosty upper sheen, a soft
// outer glow, scalloped ripple rings while listening and speech-cadenced pulsing while
// responding. The silhouette stays amorphous: it is the app's own `AnimatableOrganicBlob`.
//
// Architecture
//   * One `TimelineView(.animation)` drives one `Canvas`. Everything is painted
//     procedurally each frame, so there are no `repeatForever` animations to retarget.
//   * `OrbCanvasMotionEngine` (a reference type held in @State) keeps phase accumulators
//     and an exponentially-smoothed copy of the per-state parameters. A state change only
//     moves the target; every parameter glides there (~95 % in 0.5 s) and no phase ever
//     jumps, so idle -> listening -> responding cross-fade instead of snapping.
//   * `OrbCanvasPainter` turns a `OrbCanvasFrame` into draw calls.
//
// Layer stack (bottom -> top)
//   1. grounding shadow + silhouette-shaped outer glow          (1 blur pass)
//   2. scalloped ripple rings, listening only                    (1 blur pass + crisp pass)
//   3. body, clipped to the blob:
//        base radial gradient (light core -> coral edge)
//        drifting colour lobes (colour flow)                     (1 blur pass)
//        listening lift + white-peach core bloom
//        fresnel edge saturation, lower-hemisphere shade, upper frosty sheen
//   4. specular lens band: halo (blur), soft core (blur), crisp hot line
//   5. rim light: soft halo (blur), dispersion fringe, crisp conic rim
//   6. top-left gloss + small lower-right counter gloss          (1 blur pass)
//   7. sparse sparkles, listening only

struct OrbCanvasBubble: View {
    var state: OrbState = .idle
    var audioLevel: CGFloat = 0

    @State private var engine = OrbCanvasMotionEngine()

    private let containerSize: CGFloat = 400

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                let frame = engine.step(
                    now: timeline.date.timeIntervalSinceReferenceDate,
                    target: OrbCanvasParams.target(for: state),
                    rawLevel: audioLevel
                )
                OrbCanvasPainter.draw(frame, in: &context, size: size)
            }
        }
        .frame(width: containerSize, height: containerSize)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Per-state parameters
// Every field is a plain Double so the whole struct can be lerped generically.

struct OrbCanvasParams {
    var breathAmp: Double       // half-amplitude of the slow breathing scale
    var breathPeriod: Double    // seconds per breath
    var morphAmp: Double        // blob bulge amplitude (fraction of radius)
    var morphSpeed: Double      // rate multiplier for the blob morph phase
    var flowSpeed: Double       // rate multiplier for the interior colour flow
    var bloom: Double           // 0...1 white-peach core bloom
    var lift: Double            // 0...1 overall body lightening
    var ripple: Double          // 0...1 ripple ring opacity
    var sparkle: Double         // 0...1 sparkle opacity
    var bandPulse: Double       // 0...1 band width / intensity follows the speech envelope
    var bandSweep: Double       // 0...1 lateral sweep of the band
    var pulse: Double           // 0...1 rhythmic scale pulses
    var levelGain: Double       // how much audioLevel scales the orb
    var jitter: Double          // 0...1 live micro-jitter
    var rimSpeed: Double        // rim shimmer / rotation rate
    var rimGain: Double         // rim brightness multiplier
    var glow: Double            // outer glow multiplier

    static let idle = OrbCanvasParams(
        breathAmp: 0.015, breathPeriod: 4.0,
        morphAmp: 0.055, morphSpeed: 1.0, flowSpeed: 1.0,
        bloom: 0, lift: 0, ripple: 0, sparkle: 0,
        bandPulse: 0, bandSweep: 0, pulse: 0,
        levelGain: 0.02, jitter: 0,
        rimSpeed: 1.0, rimGain: 1.0, glow: 1.0
    )

    static let listening = OrbCanvasParams(
        breathAmp: 0.010, breathPeriod: 2.6,
        morphAmp: 0.110, morphSpeed: 2.3, flowSpeed: 1.9,
        bloom: 1, lift: 0.35, ripple: 1, sparkle: 1,
        bandPulse: 0.35, bandSweep: 0.25, pulse: 0,
        levelGain: 0.08, jitter: 1,
        rimSpeed: 3.0, rimGain: 1.25, glow: 1.55
    )

    static let responding = OrbCanvasParams(
        breathAmp: 0.010, breathPeriod: 3.0,
        morphAmp: 0.085, morphSpeed: 1.6, flowSpeed: 3.0,
        bloom: 0.22, lift: 0.12, ripple: 0.10, sparkle: 0,
        bandPulse: 1, bandSweep: 1, pulse: 1,
        levelGain: 0.05, jitter: 0.3,
        rimSpeed: 1.8, rimGain: 1.1, glow: 1.2
    )

    static func target(for state: OrbState) -> OrbCanvasParams {
        switch state {
        case .idle: return .idle
        case .listening: return .listening
        case .responding: return .responding
        }
    }

    private static let lerpKeys: [WritableKeyPath<OrbCanvasParams, Double>] = [
        \.breathAmp, \.breathPeriod, \.morphAmp, \.morphSpeed, \.flowSpeed,
        \.bloom, \.lift, \.ripple, \.sparkle,
        \.bandPulse, \.bandSweep, \.pulse,
        \.levelGain, \.jitter, \.rimSpeed, \.rimGain, \.glow
    ]

    /// Moves every field a fraction `k` of the way toward `target`.
    mutating func approach(_ target: OrbCanvasParams, by k: Double) {
        for key in Self.lerpKeys {
            self[keyPath: key] += (target[keyPath: key] - self[keyPath: key]) * k
        }
    }
}

// MARK: - Per-frame snapshot handed to the painter

struct OrbCanvasFrame {
    var p: OrbCanvasParams
    var level: Double        // smoothed audio level 0...1
    var t: Double            // seconds since the orb appeared
    var breathPhase: Double
    var morphPhase: Double
    var flowPhase: Double
    var ripplePhase: Double  // 1 unit = one ripple period
    var sweepPhase: Double
    var rimPhase: Double
    var env: Double          // 0...1 speech-like pulse envelope
}

// MARK: - Motion engine
// Reference type so the Canvas renderer can advance it without touching view state.

final class OrbCanvasMotionEngine {
    private var params = OrbCanvasParams.idle
    private var level: Double = 0
    private var lastTime: TimeInterval?
    private var clock: Double = 0
    private var breathPhase: Double = 0
    private var morphPhase: Double = 0
    private var flowPhase: Double = 0
    private var ripplePhase: Double = 0
    private var pulsePhase: Double = 0
    private var sweepPhase: Double = 0
    private var rimPhase: Double = 0

    /// Seconds for the parameter glide to reach ~63 %; 3 tau (~0.5 s) reaches ~95 %.
    private let glideTau: Double = 0.17
    private let ripplePeriod: Double = 1.4

    func step(now: TimeInterval, target: OrbCanvasParams, rawLevel: CGFloat) -> OrbCanvasFrame {
        let dt: Double
        if let last = lastTime {
            dt = min(max(now - last, 0), 1.0 / 20.0)   // clamp after backgrounding
        } else {
            dt = 0
            params = target                            // first frame: no glide-in from idle
        }
        lastTime = now
        clock += dt

        // Glide every parameter toward the current state's targets. Retargetable at any moment.
        params.approach(target, by: 1 - exp(-dt / glideTau))

        // Audio level: fast attack, slower release so it reads as speech, not noise.
        let raw = Double(min(max(rawLevel, 0), 1))
        let levelTau = raw > level ? 0.045 : 0.20
        level += (raw - level) * (1 - exp(-dt / levelTau))

        // Phase accumulators: rates come from the smoothed params, so speed changes never jump.
        breathPhase += dt * (2 * .pi / max(params.breathPeriod, 0.5))
        morphPhase += dt * params.morphSpeed
        flowPhase += dt * params.flowSpeed
        ripplePhase += dt / ripplePeriod
        rimPhase += dt * params.rimSpeed
        sweepPhase += dt * params.bandSweep * (1.4 + 2.2 * level)
        pulsePhase += dt * (2 * .pi / 0.66) * (0.85 + 0.45 * level)

        return OrbCanvasFrame(
            p: params,
            level: level,
            t: clock,
            breathPhase: breathPhase,
            morphPhase: morphPhase,
            flowPhase: flowPhase,
            ripplePhase: ripplePhase,
            sweepPhase: sweepPhase,
            rimPhase: rimPhase,
            env: Self.speechEnvelope(pulsePhase)
        )
    }

    /// Two positive half-sines at incommensurate rates: short, uneven 0.5-0.8 s pulses.
    private static func speechEnvelope(_ phase: Double) -> Double {
        let a = max(0, sin(phase))
        let b = max(0, sin(phase * 0.61 + 1.1))
        return min(1, 0.6 * a * a + 0.5 * b * b)
    }
}

// MARK: - Palette (Siri's rainbow dispersion mapped onto our warm palette)

enum OrbCanvasPalette {
    static let coral = AppColors.gradientCoral            // #FF7158
    static let amber = AppColors.gradientAmber            // #E8A84C
    static let peach = AppColors.gradientPeach            // #FFC068
    static let terracotta = AppColors.terracotta          // #B85C38
    static let warmWhite = Color(hex: "FFFBF4")
    static let peachWhite = peach.mix(with: .white, by: 0.55)
    static let deepCoral = coral.mix(with: terracotta, by: 0.45)
}

// MARK: - Geometry shared by the painter passes

struct OrbCanvasGeometry {
    let center: CGPoint
    let radius: Double       // current (scaled) base radius
    let blob: Path           // amorphous silhouette
    let leftBulge: Double
    let rightBulge: Double
    let maxExtent: Double    // half the smaller canvas side
}

// MARK: - Painter

enum OrbCanvasPainter {
    private typealias P = OrbCanvasPalette

    static func draw(_ f: OrbCanvasFrame, in ctx: inout GraphicsContext, size: CGSize) {
        let p = f.p
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let halfSide = Double(min(size.width, size.height)) / 2
        let baseRadius = halfSide * 0.55                                   // 220 pt diameter in a 400 pt box

        // Scale: breathing + live jitter + audio level + speech pulses.
        let breathing = 1 + p.breathAmp * (1 + sin(f.breathPhase))         // idle: 1.00 ... 1.03
        let jitter = p.jitter * 0.012 * (0.6 * sin(f.t * 13.1) + 0.4 * sin(f.t * 7.3 + 1))
        let pulse = p.pulse * (0.028 + 0.06 * f.level) * f.env
        let scale = breathing + jitter + p.levelGain * f.level + pulse
        let R = baseRadius * scale

        // Silhouette: sums of incommensurate sines so the morph never visibly repeats.
        let m = f.morphPhase
        let a = p.morphAmp
        let top = a * (0.6 * sin(m * 0.61) + 0.4 * sin(m * 1.13 + 1.0))
        let right = a * (0.6 * sin(m * 0.53 + 2.1) + 0.4 * sin(m * 0.97 + 0.4))
        let bottom = a * (0.6 * sin(m * 0.71 + 4.2) + 0.4 * sin(m * 1.31 + 2.5))
        let left = a * (0.6 * sin(m * 0.47 + 1.4) + 0.4 * sin(m * 1.07 + 3.3))
        let blobRect = CGRect(x: center.x - R, y: center.y - R, width: 2 * R, height: 2 * R)
        let blob = AnimatableOrganicBlob(
            topBulge: top, rightBulge: right, bottomBulge: bottom, leftBulge: left
        ).path(in: blobRect)

        let g = OrbCanvasGeometry(
            center: center, radius: R, blob: blob,
            leftBulge: left, rightBulge: right, maxExtent: halfSide
        )

        drawGlow(f, ctx: &ctx, g: g)
        if p.ripple > 0.004 { drawRipples(f, ctx: &ctx, g: g) }
        drawBody(f, ctx: &ctx, g: g)
        drawBand(f, ctx: &ctx, g: g)
        drawRim(f, ctx: &ctx, g: g)
        drawGloss(f, ctx: &ctx, g: g)
        if p.sparkle > 0.01 { drawSparkles(f, ctx: &ctx, g: g) }
    }

    // MARK: Layer 1 - shadow + outer glow

    private static func drawGlow(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let p = f.p
        let R = g.radius
        let pulse = 1 + 0.12 * sin(f.breathPhase + 0.8)
        let glowAlpha = 0.24 * p.glow * pulse + 0.10 * p.bloom + 0.08 * f.level * (p.bloom + p.pulse)

        var blurred = ctx
        blurred.addFilter(.blur(radius: 18))
        blurred.drawLayer { layer in
            // Faint warm grounding shadow so the marble sits on the beige.
            let shadowRect = CGRect(x: g.center.x - R * 0.70, y: g.center.y + R * 0.05,
                                    width: R * 1.40, height: R * 0.90)
            layer.fill(Path(ellipseIn: shadowRect), with: .color(tint(P.terracotta, 0.09)))

            // Glow that follows the amorphous silhouette.
            let glowPath = scaled(g.blob, by: 1.28, about: g.center)
            let gradient = Gradient(stops: [
                .init(color: tint(P.coral, glowAlpha), location: 0.30),
                .init(color: tint(P.peach, glowAlpha * 0.55), location: 0.72),
                .init(color: tint(P.peach, 0), location: 1.0)
            ])
            layer.fill(glowPath, with: .radialGradient(gradient, center: g.center,
                                                       startRadius: 0, endRadius: R * 1.36))
        }
    }

    // MARK: Layer 2 - scalloped ripple rings (listening)

    private struct Ring {
        let path: Path
        let color: Color
        let alpha: Double
        let width: Double
    }

    private static func drawRipples(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let p = f.p
        let R = g.radius
        let outerRadius = min(R * 1.72, g.maxExtent - 6)   // never leaves the container
        let ringCount = 4

        var rings: [Ring] = []
        rings.reserveCapacity(ringCount)
        for i in 0..<ringCount {
            let prog = fract(f.ripplePhase + Double(i) / Double(ringCount))
            let eased = 1 - pow(1 - prog, 1.6)
            let radius = R + (outerRadius - R) * eased
            let fadeIn = smoothstep(0, 0.12, prog)
            let alpha = p.ripple * fadeIn * pow(1 - prog, 1.4) * (0.55 + 0.35 * f.level)
            let amplitude = (0.045 + 0.03 * prog) * (1 + 0.5 * f.level)
            let path = scallop(center: g.center, radius: radius, amplitude: amplitude,
                               lobes: 6, phase: f.ripplePhase * 0.9 + Double(i) * 0.5)
            let color: Color = prog < 0.5
                ? P.peachWhite.mix(with: P.coral, by: prog * 2)
                : P.coral.mix(with: P.amber, by: (prog - 0.5) * 2)
            rings.append(Ring(path: path, color: color, alpha: alpha, width: 1.4 + 2.2 * (1 - prog)))
        }

        var blurred = ctx
        blurred.addFilter(.blur(radius: 2.5))
        blurred.drawLayer { layer in
            for ring in rings {
                layer.stroke(ring.path, with: .color(tint(ring.color, ring.alpha)), lineWidth: ring.width + 1.5)
            }
        }
        for ring in rings {
            ctx.stroke(ring.path, with: .color(tint(ring.color, ring.alpha * 0.55)), lineWidth: ring.width * 0.6)
        }
    }

    // MARK: Layer 3 - glass body

    private static func drawBody(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let p = f.p
        let R = g.radius
        let c = g.center
        var body = ctx
        body.clip(to: g.blob)

        // Base: light translucent core that saturates toward the edge (fresnel depth).
        let core = P.peach.mix(with: .white, by: 0.50 + 0.38 * p.lift)
        let baseCenter = CGPoint(x: c.x - R * 0.06, y: c.y - R * 0.14)
        body.fill(g.blob, with: .radialGradient(Gradient(stops: [
            .init(color: core, location: 0),
            .init(color: P.peach, location: 0.40),
            .init(color: P.amber, location: 0.70),
            .init(color: P.coral, location: 1.0)
        ]), center: baseCenter, startRadius: 0, endRadius: R * 1.12))

        // Interior colour flow: soft lobes drifting on incommensurate orbits.
        var flow = body
        flow.addFilter(.blur(radius: 16))
        flow.drawLayer { layer in
            let fp = f.flowPhase
            lobe(&layer, at: CGPoint(x: c.x + R * 0.34 * cos(fp * 0.50), y: c.y + R * 0.30 * sin(fp * 0.50)),
                 radius: R * 0.62, color: P.coral, alpha: 0.80)
            lobe(&layer, at: CGPoint(x: c.x + R * 0.32 * cos(-fp * 0.37 + 2.0), y: c.y + R * 0.36 * sin(-fp * 0.37 + 2.0)),
                 radius: R * 0.52, color: P.amber, alpha: 0.70)
            lobe(&layer, at: CGPoint(x: c.x + R * 0.26 * cos(fp * 0.43 + 4.0), y: c.y + R * 0.24 * sin(fp * 0.43 + 4.0)),
                 radius: R * 0.46, color: P.peachWhite, alpha: 0.75)
            lobe(&layer, at: CGPoint(x: c.x + R * 0.42 * cos(fp * 0.29 + 1.0), y: c.y + R * 0.42 * sin(fp * 0.29 + 1.0)),
                 radius: R * 0.40, color: P.deepCoral, alpha: 0.40)
        }

        // Listening: the whole body lifts toward white.
        if p.lift > 0.002 {
            body.fill(g.blob, with: .color(tint(.white, 0.30 * p.lift)))
        }

        // Listening: white-peach core bloom with a thin warm fringe.
        if p.bloom > 0.002 {
            let wobble = 0.03 * sin(f.t * 3.1) + 0.02 * sin(f.t * 5.3 + 1)
            let bloomRadius = R * (0.64 + 0.12 * f.level + wobble)
            let b = p.bloom
            body.fill(g.blob, with: .radialGradient(Gradient(stops: [
                .init(color: tint(.white, 0.95 * b), location: 0),
                .init(color: tint(P.peachWhite, 0.80 * b), location: 0.42),
                .init(color: tint(P.peach, 0.40 * b), location: 0.62),
                .init(color: tint(P.coral, 0.22 * b), location: 0.74),
                .init(color: tint(P.coral, 0), location: 1.0)
            ]), center: c, startRadius: 0, endRadius: bloomRadius))
        }

        // Fresnel: edge darker / more saturated.
        body.fill(g.blob, with: .radialGradient(Gradient(stops: [
            .init(color: tint(P.coral, 0), location: 0.56),
            .init(color: tint(P.coral, 0.30), location: 0.84),
            .init(color: tint(P.deepCoral, 0.62), location: 1.0)
        ]), center: c, startRadius: 0, endRadius: R * 1.08))

        // Lower hemisphere sits in shade.
        body.fill(g.blob, with: .linearGradient(Gradient(stops: [
            .init(color: tint(P.terracotta, 0), location: 0),
            .init(color: tint(P.terracotta, 0.06), location: 0.5),
            .init(color: tint(P.terracotta, 0.24), location: 1)
        ]), startPoint: CGPoint(x: c.x, y: c.y - R * 0.1), endPoint: CGPoint(x: c.x, y: c.y + R)))

        // Upper hemisphere frosty sheen.
        body.fill(g.blob, with: .linearGradient(Gradient(stops: [
            .init(color: tint(.white, 0.36), location: 0),
            .init(color: tint(.white, 0.12), location: 0.45),
            .init(color: tint(.white, 0), location: 1)
        ]), startPoint: CGPoint(x: c.x, y: c.y - R), endPoint: CGPoint(x: c.x, y: c.y + R * 0.05)))
    }

    private static func lobe(_ layer: inout GraphicsContext, at point: CGPoint, radius: Double, color: Color, alpha: Double) {
        let rect = CGRect(x: point.x - radius, y: point.y - radius * 0.9, width: radius * 2, height: radius * 1.8)
        let gradient = Gradient(colors: [tint(color, alpha), tint(color, alpha * 0.45), tint(color, 0)])
        layer.fill(Path(ellipseIn: rect), with: .radialGradient(gradient, center: point, startRadius: 0, endRadius: radius))
    }

    // MARK: Layer 4 - specular lens band

    private static func drawBand(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let p = f.p
        let R = g.radius

        let tilt = Angle(radians: 0.052 * sin(f.t * 0.35 + 0.5))                  // +-3 deg
        let yOffset = R * 0.05 * sin(f.t * 0.27 + 1.0)                             // +-5 % vertical drift
        let xShift = R * 0.10 * p.bandSweep * sin(f.sweepPhase)                    // responding: sweeps
        let breathe = 1 + 0.18 * sin(f.t * 0.5 + 2.0)                              // width breathes
        let pulseWidth = 1 + p.bandPulse * (0.95 * f.env - 0.15)                   // responding: pulses
        let halfHeight = R * 0.075 * breathe * pulseWidth * (1 + 0.35 * p.bloom)
        let intensity = min(1.0, 0.82 + 0.08 * sin(f.t * 0.9) + p.bandPulse * (0.6 * f.env - 0.22) + 0.15 * p.bloom)

        var band = ctx
        band.clip(to: g.blob)
        band.translateBy(x: g.center.x + xShift, y: g.center.y + yOffset)
        band.rotate(by: tilt)

        // Reach past the rim on both sides so the clip makes the tips meet the edge.
        let leftLength = R * (1 + max(g.leftBulge, 0) + 0.03)
        let rightLength = R * (1 + max(g.rightBulge, 0) + 0.03)
        let start = CGPoint(x: -leftLength, y: 0)
        let end = CGPoint(x: rightLength, y: 0)

        func shading(_ alpha: Double) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: [
                .init(color: tint(P.coral, 0), location: 0),
                .init(color: tint(P.coral, 0.75 * alpha), location: 0.06),      // warm fringe, left tip
                .init(color: tint(P.warmWhite, 0.92 * alpha), location: 0.18),
                .init(color: tint(.white, alpha), location: 0.5),
                .init(color: tint(P.warmWhite, 0.92 * alpha), location: 0.82),
                .init(color: tint(P.amber, 0.75 * alpha), location: 0.94),      // amber fringe, right tip
                .init(color: tint(P.amber, 0), location: 1)
            ]), startPoint: start, endPoint: end)
        }

        // Bloom halo around the band.
        var halo = band
        halo.addFilter(.blur(radius: 10))
        halo.fill(lens(left: leftLength, right: rightLength, halfHeight: halfHeight * 2.8), with: shading(0.5 * intensity))

        // Soft core.
        var core = band
        core.addFilter(.blur(radius: 2))
        core.fill(lens(left: leftLength, right: rightLength, halfHeight: halfHeight), with: shading(intensity))

        // Crisp hot line through the middle.
        band.fill(lens(left: leftLength, right: rightLength, halfHeight: halfHeight * 0.32),
                  with: .linearGradient(Gradient(stops: [
                      .init(color: tint(.white, 0), location: 0),
                      .init(color: tint(.white, 0.9 * intensity), location: 0.35),
                      .init(color: tint(.white, 0.9 * intensity), location: 0.65),
                      .init(color: tint(.white, 0), location: 1)
                  ]), startPoint: start, endPoint: end))
    }

    /// Asymmetric lens: the upper edge peaks left of centre, the lower edge right of it,
    /// which gives the slight curvature of the Siri band.
    private static func lens(left: Double, right: Double, halfHeight h: Double) -> Path {
        var path = Path()
        let x0 = -left
        let x1 = right
        path.move(to: CGPoint(x: x0, y: 0))
        path.addCurve(to: CGPoint(x: x1, y: 0),
                      control1: CGPoint(x: x0 * 0.45, y: -h * 1.6),
                      control2: CGPoint(x: x1 * 0.30, y: -h * 1.1))
        path.addCurve(to: CGPoint(x: x0, y: 0),
                      control1: CGPoint(x: x1 * 0.45, y: h * 1.6),
                      control2: CGPoint(x: x0 * 0.30, y: h * 1.1))
        path.closeSubpath()
        return path
    }

    // MARK: Layer 5 - rim light

    private static func drawRim(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let p = f.p
        let angle = Angle(radians: 0.16 * sin(0.45 * f.rimPhase) + 0.06 * f.rimPhase)   // shimmer + slow rotation
        let gain = min(1.3, (0.85 + 0.15 * sin(f.rimPhase * 0.8)) * p.rimGain)

        // Conic stops run clockwise from 3 o'clock: 0.125 = lower-right, 0.625 = upper-left.
        func rim(_ k: Double) -> Gradient {
            let w = P.warmWhite
            return Gradient(stops: [
                .init(color: tint(w, 0.30 * k), location: 0.0),
                .init(color: tint(w, 0.85 * k), location: 0.125),
                .init(color: tint(w, 0.30 * k), location: 0.25),
                .init(color: tint(w, 0.06 * k), location: 0.38),
                .init(color: tint(w, 0.35 * k), location: 0.5),
                .init(color: tint(w, 1.00 * k), location: 0.625),
                .init(color: tint(w, 0.65 * k), location: 0.75),
                .init(color: tint(w, 0.12 * k), location: 0.875),
                .init(color: tint(w, 0.30 * k), location: 1.0)
            ])
        }

        // Soft halo of the rim: also reads as the frosty fresnel just inside the edge.
        var soft = ctx
        soft.addFilter(.blur(radius: 3.5))
        soft.stroke(g.blob, with: .conicGradient(rim(0.55 * gain), center: g.center, angle: angle), lineWidth: 5)

        // Dispersion fringe just outside the rim: coral on the left, amber on the right.
        let fringe = scaled(g.blob, by: 1.012, about: g.center)
        let dispersion = Gradient(stops: [
            .init(color: tint(P.amber, 0.55 * gain), location: 0),
            .init(color: tint(P.amber, 0), location: 0.14),
            .init(color: tint(P.coral, 0), location: 0.36),
            .init(color: tint(P.coral, 0.65 * gain), location: 0.5),
            .init(color: tint(P.coral, 0), location: 0.64),
            .init(color: tint(P.amber, 0), location: 0.86),
            .init(color: tint(P.amber, 0.55 * gain), location: 1)
        ])
        ctx.stroke(fringe, with: .conicGradient(dispersion, center: g.center,
                                                angle: Angle(radians: angle.radians * 0.5)), lineWidth: 1.4)

        // Crisp rim.
        ctx.stroke(g.blob, with: .conicGradient(rim(gain), center: g.center, angle: angle), lineWidth: 1.5)
    }

    // MARK: Layer 6 - gloss

    private static func drawGloss(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let R = g.radius
        let c = g.center
        var blurred = ctx
        blurred.addFilter(.blur(radius: 4))
        blurred.drawLayer { layer in
            // Main top-left gloss, drifting a few points so it feels lit rather than stamped.
            var main = layer
            main.translateBy(x: c.x - R * 0.36 + 3 * sin(f.t * 0.30), y: c.y - R * 0.47 + 2 * sin(f.t * 0.23 + 1))
            main.rotate(by: .degrees(-38))
            let mainRect = CGRect(x: -R * 0.19, y: -R * 0.07, width: R * 0.38, height: R * 0.14)
            main.fill(Path(ellipseIn: mainRect), with: .radialGradient(
                Gradient(colors: [tint(.white, 0.95), tint(.white, 0.55), tint(.white, 0)]),
                center: .zero, startRadius: 0, endRadius: R * 0.20))

            // Small counter gloss lower-right (the second bright point of the Siri rim).
            var counter = layer
            counter.translateBy(x: c.x + R * 0.40, y: c.y + R * 0.50)
            counter.rotate(by: .degrees(-38))
            let counterRect = CGRect(x: -R * 0.11, y: -R * 0.035, width: R * 0.22, height: R * 0.07)
            counter.fill(Path(ellipseIn: counterRect), with: .radialGradient(
                Gradient(colors: [tint(.white, 0.45), tint(.white, 0)]),
                center: .zero, startRadius: 0, endRadius: R * 0.12))
        }
    }

    // MARK: Layer 7 - sparkles (listening)

    private static func drawSparkles(_ f: OrbCanvasFrame, ctx: inout GraphicsContext, g: OrbCanvasGeometry) {
        let p = f.p
        let R = g.radius
        let maxDistance = g.maxExtent - 4
        for i in 0..<18 {
            let u1 = hash(Double(i) + 0.13)
            let u2 = hash(Double(i) + 7.70)
            let u3 = hash(Double(i) + 3.10)
            let angle = u1 * 2 * .pi + f.t * 0.06 * (u2 - 0.5)
            let drift = 5 * sin(f.t * 0.5 + u3 * 6.28)
            let distance = min(R * (1.10 + 0.62 * u2) + drift, maxDistance)
            let twinkle = pow(0.5 + 0.5 * sin(f.t * (1.6 + 1.4 * u3) + u1 * 6.28), 5)
            let alpha = p.sparkle * twinkle * (0.45 + 0.45 * u2)
            guard alpha > 0.02 else { continue }
            let s = 1.0 + 1.3 * u3
            let x = g.center.x + distance * cos(angle)
            let y = g.center.y + distance * sin(angle)
            let color = u2 > 0.5 ? P.coral : P.amber
            ctx.fill(Path(ellipseIn: CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s)),
                     with: .color(tint(color, alpha)))
        }
    }

    // MARK: Helpers

    /// r(theta) = R * (1 + a * sin(lobes * theta + phase) + 0.35 a * sin(3 theta - 0.7 phase))
    private static func scallop(center: CGPoint, radius: Double, amplitude: Double,
                                lobes: Int, phase: Double, segments: Int = 72) -> Path {
        var path = Path()
        for i in 0...segments {
            let theta = Double(i) / Double(segments) * 2 * .pi
            let modulation = 1 + amplitude * (sin(Double(lobes) * theta + phase) + 0.35 * sin(3 * theta - 0.7 * phase))
            let r = radius * modulation
            let point = CGPoint(x: center.x + r * cos(theta), y: center.y + r * sin(theta))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    private static func scaled(_ path: Path, by s: Double, about c: CGPoint) -> Path {
        let transform = CGAffineTransform(translationX: c.x, y: c.y)
            .scaledBy(x: s, y: s)
            .translatedBy(x: -c.x, y: -c.y)
        return path.applying(transform)
    }

    private static func tint(_ color: Color, _ alpha: Double) -> Color {
        color.opacity(min(max(alpha, 0), 1))
    }

    private static func fract(_ x: Double) -> Double {
        x - floor(x)
    }

    private static func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = min(max((x - e0) / (e1 - e0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    private static func hash(_ x: Double) -> Double {
        fract(sin(x * 12.9898 + 78.233) * 43758.5453)
    }
}

// MARK: - Previews

/// Interactive harness: switch state and drag the level to check retargeting.
private struct OrbCanvasPreviewHarness: View {
    @State private var state: OrbState = .idle
    @State private var level: CGFloat = 0

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 8) {
                OrbCanvasBubble(state: state, audioLevel: level)
                    .frame(width: 400, height: 400)
                Picker("State", selection: $state) {
                    ForEach(OrbState.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                Slider(value: $level, in: 0...1)
                    .padding(.horizontal)
            }
        }
    }
}

#Preview("Canvas - Idle") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbCanvasBubble(state: .idle, audioLevel: 0)
            .frame(width: 400, height: 400)
    }
}

#Preview("Canvas - Listening") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbCanvasBubble(state: .listening, audioLevel: 0.6)
            .frame(width: 400, height: 400)
    }
}

#Preview("Canvas - Responding") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbCanvasBubble(state: .responding, audioLevel: 0.5)
            .frame(width: 400, height: 400)
    }
}

#Preview("Canvas - Harness") {
    OrbCanvasPreviewHarness()
}
#endif
