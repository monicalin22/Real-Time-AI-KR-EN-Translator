// MARK: - Orb exploration: “Marble” (Sep 29, 2026)
//
// One of the six candidates from the “New Siri” orb exploration, restored on Nov 18, 2026 from the
// session that generated it (its scratch copy was gone). Its types were renamed from SiriGlass… to
// OrbMarble… so it can sit next to the shipped SiriGlassBubble. Shown by the ORB dropdown in the live
// screen's debug panel on the explorations branch. Debug builds only.

#if DEBUG
import SwiftUI

// MARK: - Siri Glass Bubble ("marble" candidate)
//
// The app's amorphous coral / amber / peach blob rendered as a warm, translucent
// glass marble wearing the sheen of Apple's 2026 Siri orb: a bright horizontal
// specular lens band, a crisp angular rim light with dispersion fringes mapped onto
// OUR palette (coral on the left, amber on the right - never a rainbow), fresnel
// depth (saturated edge, lighter interior), a frosty upper hemisphere, a top-left
// gloss and a soft outer glow. Designed for the beige (#F2E6DA) background.
//
// Motion is 100% TimelineView math. `OrbMarbleMotionEngine` accumulates oscillator
// phases at per-state rates and cross-fades per-state amplitudes over 0.5 s, so a
// state change retargets smoothly (phases never reset, nothing snaps). `audioLevel`
// is passed through a fast-attack / slow-release envelope and only ADDS amplitude;
// every state is fully alive at level 0.
//
// Layer stack (top -> bottom), rendered in one `drawingGroup`:
//   rim (exact silhouette)  crisp angular-gradient stroke, brightest upper-left
//                           dispersion stroke (coral left / amber right, offset)
//                           soft rim halo (blurred stroke, plusLighter)
//   interior (clipped)      top-left gloss + sharp dot
//                           specular lens band (crisp copy + blurred bloom copy, screen)
//                           bloom core (white-peach, screen)       <- listening
//                           bottom caustic (peach, screen)
//                           fresnel edge (blurred inner stroke, multiply)
//                           lower-hemisphere shade (multiply)
//                           upper-hemisphere frost
//                           inner light (radial, interior lighter)
//                           flowing colour (2 orbiting blurred ellipses)
//                           base gradient body (peach -> amber -> coral, rotating)
//   outside                 outer glow (blurred blob)
//                           sparkles                              <- listening
//                           scalloped ripple rings                <- listening
//
// Blurred layers: 10 (glow, flow, fresnel, caustic, bloom, band x2, gloss, halo).

struct OrbMarbleBubble: View {
    var state: OrbState = .idle
    var audioLevel: CGFloat = 0

    @State private var engine = OrbMarbleMotionEngine()

    private let containerSize: CGFloat = 400
    private let orbSize: CGFloat = 218

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let frame = engine.step(
                now: context.date.timeIntervalSinceReferenceDate,
                state: state,
                level: audioLevel
            )
            OrbMarbleOrbRenderer(frame: frame, orbSize: orbSize, containerSize: containerSize)
        }
        .frame(width: containerSize, height: containerSize)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Palette
// Siri's chromatic dispersion re-mapped onto the orb's own colours.

private enum OrbMarblePalette {
    static let coral = AppColors.gradientCoral          // #FF7158
    static let amber = AppColors.gradientAmber          // #E8A84C
    static let peach = AppColors.gradientPeach          // #FFC068
    static let ember = Color(hex: "E0603F")             // coral pushed darker (lower hemisphere)
    static let terracotta = Color(hex: "C4462E")        // saturated edge for the fresnel band
    static let cream = Color(hex: "FFE9CF")             // peach pushed towards white
    static let warmWhite = Color(hex: "FFF6EC")
    static let white = Color(hex: "FEFEFE")
}

// MARK: - Per-frame parameters
// Everything the renderer needs for one frame. Produced by the motion engine.

struct OrbMarbleFrame {
    var time: Double = 0
    var idle: Double = 1
    var listening: Double = 0
    var responding: Double = 0
    var level: Double = 0

    // Silhouette
    var scale: CGFloat = 1
    var top: CGFloat = 0
    var right: CGFloat = 0
    var bottom: CGFloat = 0
    var left: CGFloat = 0

    // Interior colour flow
    var flowAngle: Double = -3 * Double.pi / 4
    var flowA: CGPoint = .zero      // unit offsets (fraction of orb size)
    var flowB: CGPoint = .zero

    // Specular lens band (fractions of orb size unless noted)
    var bandY: CGFloat = 0
    var bandTilt: Double = 0        // degrees
    var bandWidth: CGFloat = 1.1
    var bandThickness: CGFloat = 0.11
    var bandIntensity: CGFloat = 0.85
    var bandSweep: CGFloat = 0

    // Rim light
    var rimAngle: Double = 0        // degrees
    var rimIntensity: CGFloat = 0.9

    // Sheen amounts (0...1-ish)
    var glow: CGFloat = 0.4
    var bloom: CGFloat = 0.1
    var frost: CGFloat = 0.9
    var caustic: CGFloat = 0.5

    // Listening extras
    var rippleOpacity: CGFloat = 0
    var ripplePhase: Double = 0
    var sparkleOpacity: CGFloat = 0
}

// MARK: - Motion engine
// Reference type held in @State so per-frame integration (phases, envelope,
// state cross-fade) persists without triggering SwiftUI invalidation.

final class OrbMarbleMotionEngine {
    private let transitionDuration: TimeInterval = 0.5

    private var lastTime: TimeInterval?
    private var elapsed: TimeInterval = 0

    // State cross-fade: weights = (idle, listening, responding), always sums to 1.
    private var weights = SIMD3<Double>(1, 0, 0)
    private var fromWeights = SIMD3<Double>(1, 0, 0)
    private var targetState: OrbState = .idle
    private var transitionStart: TimeInterval = 0

    // Smoothed audio level (0...1)
    private var level: Double = 0

    // Oscillator phases (radians). They only ever advance, at state-blended rates.
    private var breath: Double = 0
    private var morph: Double = 0
    private var band: Double = 0
    private var rim: Double = 0
    private var flow: Double = 0
    private var pulse: Double = 0
    private var ripple: Double = 0
    private var jitter: Double = 0

    private static func weights(for state: OrbState) -> SIMD3<Double> {
        switch state {
        case .idle: return SIMD3<Double>(1, 0, 0)
        case .listening: return SIMD3<Double>(0, 1, 0)
        case .responding: return SIMD3<Double>(0, 0, 1)
        }
    }

    func step(now: TimeInterval, state: OrbState, level rawLevel: CGFloat) -> OrbMarbleFrame {
        // --- Time step (0 on first frame or when SwiftUI re-evaluates the same frame).
        let dt: Double
        if let last = lastTime {
            dt = min(max(now - last, 0), 0.1)
        } else {
            dt = 0
            targetState = state
            weights = Self.weights(for: state)
            fromWeights = weights
            transitionStart = now - transitionDuration
        }
        lastTime = now
        elapsed += dt

        // --- State retarget: fade from wherever we currently are, over 0.5 s (smoothstep).
        if state != targetState {
            fromWeights = weights
            targetState = state
            transitionStart = now
        }
        let target = Self.weights(for: targetState)
        let raw = min(1, max(0, (now - transitionStart) / transitionDuration))
        let eased = raw * raw * (3 - 2 * raw)
        weights = fromWeights + (target - fromWeights) * eased
        let wI = weights.x
        let wL = weights.y
        let wR = weights.z

        // --- Audio envelope: fast attack, slower release.
        let targetLevel = Double(min(max(rawLevel, 0), 1))
        let follow = targetLevel > level ? 1 - exp(-dt * 30) : 1 - exp(-dt * 8)
        level += (targetLevel - level) * follow
        let lv = level

        func mix(_ i: Double, _ l: Double, _ r: Double) -> Double {
            i * wI + l * wL + r * wR
        }

        // --- Phases advance at blended rates (cycles per second).
        let tau = 2 * Double.pi
        breath += tau * dt * mix(1 / 4.0, 1 / 2.2, 1 / 3.0)
        morph  += tau * dt * mix(0.26, 0.62, 0.45)
        band   += tau * dt * mix(1 / 6.5, 1 / 3.2, 1 / 2.2)
        rim    += tau * dt * mix(1 / 14.0, 1 / 6.0, 1 / 9.0)
        flow   += tau * dt * mix(1 / 22.0, 1 / 11.0, 1 / 6.5)
        pulse  += tau * dt * mix(1 / 1.6, 1 / 1.0, 1 / 0.62)
        ripple += tau * dt / 1.4
        jitter += tau * dt * 6.5

        // --- Responding cadence: short (~0.62 s) speech-like pulses whose height
        //     varies pulse to pulse. Level scales it but never gates it.
        let cycle = (pulse / tau).truncatingRemainder(dividingBy: 1)
        let bump = pow(sin(cycle * Double.pi), 2)
        let pulseEnvelope = bump * (0.62 + 0.38 * sin(pulse * 0.37 + 1.0))
        let respondAmp = 0.35 + 0.65 * lv
        let cadence = pulseEnvelope * respondAmp

        var f = OrbMarbleFrame()
        f.time = elapsed
        f.idle = wI
        f.listening = wL
        f.responding = wR
        f.level = lv

        // --- Scale: idle breathes 1.00-1.03 (~4 s); listening = 1 + 0.08*level + jitter;
        //     responding pulses rhythmically.
        let jit = 0.009 * (0.4 + 0.6 * lv) * (0.6 * sin(jitter) + 0.4 * sin(jitter * 1.73 + 0.4))
        let scaleIdle = 1.015 + 0.015 * sin(breath)
        let scaleListen = 1.012 + 0.010 * sin(breath) + 0.08 * lv + jit
        let scaleRespond = 1.008 + 0.006 * sin(breath) + 0.05 * cadence
        f.scale = CGFloat(mix(scaleIdle, scaleListen, scaleRespond))

        // --- Amorphous morph: four bulges on one continuous phase with irrational ratios.
        let amp = mix(0.045, 0.085 + 0.03 * lv, 0.06 + 0.03 * cadence)
        f.top = CGFloat(amp * sin(morph))
        f.right = CGFloat(amp * sin(morph * 1.31 + 1.7))
        f.bottom = CGFloat(amp * sin(morph * 0.83 + 3.1))
        f.left = CGFloat(amp * sin(morph * 1.17 + 4.6))

        // --- Interior colour flow: gradient direction swings around top-left -> bottom-right
        //     while two colour clouds orbit. Faster when responding.
        f.flowAngle = -3 * Double.pi / 4 + 0.9 * sin(flow * 0.5)
        f.flowA = CGPoint(x: 0.22 * cos(flow), y: 0.18 * sin(flow * 1.3))
        f.flowB = CGPoint(x: -0.20 * cos(flow * 0.8 + 1.0), y: 0.20 * sin(flow * 1.1 + 2.0))

        // --- Specular lens band.
        let drift = sin(band * 0.8)
        let tilt = sin(band * 0.6 + 1.3)
        f.bandY = CGFloat(mix(0.05 * drift, 0.04 * drift, 0.025 * drift))
        f.bandTilt = mix(3.0 * tilt, 2.5 * tilt, 2.0 * tilt)
        f.bandWidth = CGFloat(mix(
            1.10 + 0.03 * sin(band * 1.1 + 0.4),
            1.12 + 0.02 * sin(band * 1.1),
            1.10 + 0.04 * cadence
        ))
        f.bandThickness = CGFloat(mix(
            0.11 + 0.015 * sin(band * 0.9 + 2.0),
            0.125 + 0.03 * lv,
            0.10 + 0.09 * cadence
        ))
        f.bandIntensity = CGFloat(mix(
            0.85 + 0.10 * sin(band * 0.7),
            1.0 + 0.25 * lv,
            0.75 + 0.55 * cadence
        ))
        f.bandSweep = CGFloat(wR * 0.09 * sin(band * 1.9) * (0.5 + 0.5 * respondAmp))

        // --- Rim light: slow shimmer/rotation of the angular gradient.
        let shimmer = sin(rim)
        f.rimAngle = mix(10 * shimmer, 14 * shimmer, 12 * shimmer)
        f.rimIntensity = CGFloat(mix(0.85 + 0.15 * sin(rim * 2.0 + 0.7), 1.0, 0.9 + 0.1 * cadence))

        // --- Sheen amounts.
        f.glow = CGFloat(mix(0.42 + 0.08 * sin(breath + 0.5), 0.62 + 0.30 * lv, 0.48 + 0.28 * cadence))
        f.bloom = CGFloat(mix(0.12 + 0.05 * sin(breath), 0.62 + 0.38 * lv, 0.20 + 0.18 * cadence))
        f.frost = CGFloat(mix(0.9, 1.0 + 0.2 * lv, 0.9 + 0.1 * cadence))
        f.caustic = CGFloat(mix(0.5 + 0.1 * sin(breath + 1.0), 0.7 + 0.2 * lv, 0.55 + 0.3 * cadence))

        // --- Listening extras (rings are very subtle while responding, absent when idle).
        f.rippleOpacity = CGFloat(mix(0, 0.85 + 0.15 * lv, 0.12))
        f.ripplePhase = ripple
        f.sparkleOpacity = CGFloat(wL)
        return f
    }
}

// MARK: - Renderer
// Pure function of a OrbMarbleFrame. Built from layered shapes + gradients.

private struct OrbMarbleOrbRenderer: View {
    let frame: OrbMarbleFrame
    let orbSize: CGFloat
    let containerSize: CGFloat

    private typealias P = OrbMarblePalette

    private var f: OrbMarbleFrame { frame }
    private var d: CGFloat { orbSize }

    private var blob: AnimatableOrganicBlob {
        AnimatableOrganicBlob(
            topBulge: f.top,
            rightBulge: f.right,
            bottomBulge: f.bottom,
            leftBulge: f.left
        )
    }

    var body: some View {
        ZStack {
            rippleRings
            sparkles
            ZStack {
                outerGlow
                glassInterior
                    .clipShape(blob)
                rimLight
            }
            .frame(width: d, height: d)
            .scaleEffect(f.scale)
        }
        .frame(width: containerSize, height: containerSize)
        .drawingGroup()
        .clipped()
    }

    // MARK: Outer glow

    private var outerGlow: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: P.coral.opacity(0.70), location: 0.00),
                        .init(color: P.coral.opacity(0.45), location: 0.55),
                        .init(color: P.peach.opacity(0.18), location: 0.82),
                        .init(color: P.peach.opacity(0.00), location: 1.00)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: d * 0.5
                )
            )
            .frame(width: d, height: d)
            .scaleEffect(1.42)
            .blur(radius: 22)
            .opacity(f.glow)
    }

    // MARK: Glass interior (clipped to the blob)

    private var glassInterior: some View {
        ZStack {
            baseBody
            flowingColour
            innerLight
            upperFrost
            lowerShade
            fresnelEdge
            bottomCaustic
            bloomCore
            specularBand
            gloss
        }
        .frame(width: d, height: d)
    }

    private var flowStart: UnitPoint {
        UnitPoint(x: 0.5 + 0.62 * cos(f.flowAngle), y: 0.5 + 0.62 * sin(f.flowAngle))
    }

    private var flowEnd: UnitPoint {
        UnitPoint(x: 0.5 - 0.62 * cos(f.flowAngle), y: 0.5 - 0.62 * sin(f.flowAngle))
    }

    /// Our palette, top-left peach to bottom-right coral, direction slowly swinging.
    private var baseBody: some View {
        blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: P.peach, location: 0.00),
                        .init(color: P.amber, location: 0.45),
                        .init(color: P.coral, location: 1.00)
                    ],
                    startPoint: flowStart,
                    endPoint: flowEnd
                )
            )
            .opacity(0.94)
    }

    /// Two soft colour clouds orbiting inside the body (one blur for both).
    private var flowingColour: some View {
        ZStack {
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [P.coral.opacity(0.85), P.coral.opacity(0.0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: d * 0.30
                    )
                )
                .frame(width: d * 0.60, height: d * 0.50)
                .offset(x: f.flowA.x * d, y: f.flowA.y * d)
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [P.amber.opacity(0.85), P.amber.opacity(0.0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: d * 0.30
                    )
                )
                .frame(width: d * 0.52, height: d * 0.62)
                .offset(x: f.flowB.x * d, y: f.flowB.y * d)
        }
        .blur(radius: 14)
    }

    /// Refraction: the interior is lighter than the edge.
    private var innerLight: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: P.warmWhite.opacity(0.55), location: 0.00),
                        .init(color: P.cream.opacity(0.28), location: 0.38),
                        .init(color: P.peach.opacity(0.00), location: 0.80)
                    ],
                    center: UnitPoint(x: 0.5, y: 0.44),
                    startRadius: 0,
                    endRadius: d * 0.5
                )
            )
    }

    /// Frosty sheen on the upper hemisphere.
    private var upperFrost: some View {
        blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: P.white.opacity(min(1, 0.46 * Double(f.frost))), location: 0.00),
                        .init(color: P.white.opacity(min(1, 0.20 * Double(f.frost))), location: 0.30),
                        .init(color: P.white.opacity(0.0), location: 0.58)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
    }

    /// Lower hemisphere darker / more saturated.
    private var lowerShade: some View {
        blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: P.ember.opacity(0.00), location: 0.40),
                        .init(color: P.ember.opacity(0.55), location: 1.00)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .blendMode(.multiply)
    }

    /// Fresnel: a wide inner stroke, blurred and multiplied, follows the exact silhouette.
    private var fresnelEdge: some View {
        blob
            .stroke(P.terracotta.opacity(0.62), lineWidth: d * 0.15)
            .blur(radius: 9)
            .blendMode(.multiply)
    }

    /// Light passing through the marble pools at the bottom.
    private var bottomCaustic: some View {
        Ellipse()
            .fill(
                RadialGradient(
                    colors: [P.cream.opacity(0.75), P.peach.opacity(0.0)],
                    center: .center,
                    startRadius: 0,
                    endRadius: d * 0.22
                )
            )
            .frame(width: d * 0.46, height: d * 0.18)
            .offset(y: d * 0.36)
            .blur(radius: 8)
            .blendMode(.screen)
            .opacity(f.caustic)
    }

    /// Listening bloom: white-peach core, faint while idle so the centre stays lit.
    private var bloomCore: some View {
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: P.white, location: 0.00),
                        .init(color: P.warmWhite.opacity(0.85), location: 0.30),
                        .init(color: P.cream.opacity(0.35), location: 0.62),
                        .init(color: P.peach.opacity(0.00), location: 1.00)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: d * 0.34
                )
            )
            .frame(width: d * 0.68, height: d * 0.68)
            .scaleEffect(0.9 + 0.18 * f.bloom)
            .blur(radius: 12)
            .blendMode(.screen)
            .opacity(f.bloom)
    }

    /// Siri's horizontal lens band: warm-white centre, coral/amber dispersion at the
    /// tapered ends where it meets the rim. A crisp copy over a blurred bloom copy.
    private var bandGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: P.coral.opacity(0.00), location: 0.00),
                .init(color: P.coral.opacity(0.90), location: 0.05),
                .init(color: P.amber.opacity(0.95), location: 0.13),
                .init(color: P.cream, location: 0.26),
                .init(color: P.white, location: 0.42),
                .init(color: P.white, location: 0.58),
                .init(color: P.cream, location: 0.74),
                .init(color: P.peach, location: 0.87),
                .init(color: P.coral.opacity(0.90), location: 0.95),
                .init(color: P.coral.opacity(0.00), location: 1.00)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var specularBand: some View {
        let width = d * f.bandWidth
        let height = d * f.bandThickness
        return ZStack {
            OrbMarbleLensShape(skew: 0.07)
                .fill(bandGradient)
                .frame(width: width, height: height * 2.2)
                .blur(radius: 9)
                .opacity(0.55 * f.bandIntensity)
            OrbMarbleLensShape(skew: 0.07)
                .fill(bandGradient)
                .frame(width: width, height: height)
                .blur(radius: 1.8)
                .opacity(min(1, f.bandIntensity))
        }
        .blendMode(.screen)
        .rotationEffect(.degrees(f.bandTilt))
        .offset(x: d * f.bandSweep, y: d * f.bandY)
    }

    /// Small top-left gloss: a soft streak plus a sharp catch-light.
    private var gloss: some View {
        ZStack {
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [P.white.opacity(0.95), P.white.opacity(0.0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: d * 0.14
                    )
                )
                .frame(width: d * 0.30, height: d * 0.12)
                .rotationEffect(.degrees(-36))
                .offset(x: -d * 0.20, y: -d * 0.29)
                .blur(radius: 3)
            Circle()
                .fill(P.white.opacity(0.92))
                .frame(width: d * 0.035, height: d * 0.035)
                .offset(x: -d * 0.245, y: -d * 0.325)
        }
        .blendMode(.screen)
        .opacity(0.8 + 0.2 * f.rimIntensity)
    }

    // MARK: Rim light (drawn on the exact silhouette, not clipped)

    /// 0 deg = 3 o'clock, clockwise. Brightest at upper-left (225 deg),
    /// second highlight lower-right (45 deg), dim at bottom-left and upper-right.
    private var rimGradient: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: P.cream.opacity(0.55), location: 0.00),
                .init(color: P.white.opacity(0.95), location: 0.11),
                .init(color: P.cream.opacity(0.40), location: 0.22),
                .init(color: P.coral.opacity(0.35), location: 0.36),
                .init(color: P.cream.opacity(0.60), location: 0.50),
                .init(color: P.white, location: 0.62),
                .init(color: P.white.opacity(0.85), location: 0.70),
                .init(color: P.cream.opacity(0.45), location: 0.86),
                .init(color: P.cream.opacity(0.55), location: 1.00)
            ],
            center: .center,
            angle: .degrees(f.rimAngle)
        )
    }

    /// Dispersion: warm coral fringe on the left, amber fringe on the right.
    private var dispersionGradient: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: P.amber.opacity(0.85), location: 0.00),
                .init(color: P.amber.opacity(0.00), location: 0.14),
                .init(color: P.coral.opacity(0.00), location: 0.36),
                .init(color: P.coral.opacity(0.95), location: 0.50),
                .init(color: P.coral.opacity(0.00), location: 0.64),
                .init(color: P.amber.opacity(0.00), location: 0.86),
                .init(color: P.amber.opacity(0.85), location: 1.00)
            ],
            center: .center,
            angle: .degrees(f.rimAngle * 0.5)
        )
    }

    private var rimLight: some View {
        ZStack {
            // Soft halo hugging the rim
            blob
                .stroke(P.warmWhite.opacity(0.7), lineWidth: 3.5)
                .blur(radius: 4)
                .blendMode(.plusLighter)
                .opacity(0.55 * f.rimIntensity)
            // Dispersion ring, nudged outward and slightly off-centre
            blob
                .stroke(dispersionGradient, lineWidth: 1.1)
                .scaleEffect(1.012)
                .offset(x: -0.5, y: 0.3)
                .opacity(0.9)
            // Crisp rim highlight
            blob
                .stroke(rimGradient, lineWidth: 1.3)
                .opacity(f.rimIntensity)
        }
        .frame(width: d, height: d)
    }

    // MARK: Listening ripples

    private var rippleGradient: LinearGradient {
        LinearGradient(
            colors: [P.coral, P.peach, P.coral],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var rippleRings: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { index in
                rippleRing(index: index)
            }
        }
        .frame(width: d, height: d)
        .opacity(f.rippleOpacity)
    }

    /// Four scalloped rings on one 1.4 s cycle, staggered by a quarter period.
    /// Each fades in fast just outside the rim, grows to ~1.64x and fades out.
    private func rippleRing(index: Int) -> some View {
        let age = (f.ripplePhase / (2 * Double.pi) + Double(index) / 4).truncatingRemainder(dividingBy: 1)
        let grow = 1.04 + 0.60 * age
        let fade = min(1, age * 6) * pow(1 - age, 1.5) * 0.8
        let lobeAmplitude = 0.035 + 0.03 * age
        let spin = Double(index) * 0.5 + age * 0.5 + f.ripplePhase * 0.12
        return OrbMarbleRippleShape(lobes: 6, amplitude: CGFloat(lobeAmplitude), rotation: spin)
            .stroke(rippleGradient, lineWidth: CGFloat(1.6 - 0.6 * age))
            .frame(width: d, height: d)
            .scaleEffect(CGFloat(grow))
            .opacity(fade)
    }

    // MARK: Listening sparkles

    private var sparkles: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { index in
                sparkle(index: index)
            }
        }
        .frame(width: d, height: d)
        .opacity(f.sparkleOpacity)
    }

    /// Sparse twinkling motes scattered between 1.1x and 1.65x the orb radius.
    private func sparkle(index: Int) -> some View {
        let n = Double(index)
        let angle = n * 2.399963 + 0.7                                    // golden-angle spread
        let shell = (n * 0.618034).truncatingRemainder(dividingBy: 1)
        let radius = 0.56 + 0.25 * shell + 0.015 * sin(f.time * 0.6 + n)  // fraction of orb size
        let twinkle = 0.5 + 0.5 * sin(f.time * (1.7 + 0.31 * n) + n * 1.9)
        let size = CGFloat(1.6 + 1.5 * (n * 0.377).truncatingRemainder(dividingBy: 1))
        let colour: Color = (index % 3 == 0) ? P.coral : P.white
        return Circle()
            .fill(colour)
            .frame(width: size, height: size)
            .offset(x: d * CGFloat(radius * cos(angle)), y: d * CGFloat(radius * sin(angle)))
            .opacity(pow(twinkle, 3) * 0.9)
    }
}

// MARK: - Lens band shape
// Pointed-end lens: widest at the centre, tapering to the tips. `skew` shifts the
// upper and lower apexes in opposite directions for a subtle on-a-sphere curvature.

struct OrbMarbleLensShape: Shape {
    var skew: CGFloat = 0.07

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let k = w * 0.28
        let s = w * skew
        let left = CGPoint(x: rect.minX, y: rect.midY)
        let right = CGPoint(x: rect.maxX, y: rect.midY)

        var path = Path()
        path.move(to: left)
        path.addCurve(
            to: right,
            control1: CGPoint(x: rect.minX + k + s, y: rect.minY),
            control2: CGPoint(x: rect.maxX - k + s, y: rect.minY)
        )
        path.addCurve(
            to: left,
            control1: CGPoint(x: rect.maxX - k - s, y: rect.maxY),
            control2: CGPoint(x: rect.minX + k - s, y: rect.maxY)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Ripple ring shape
// Organic scalloped ring: a circle whose radius wobbles with `lobes` cosine lobes.

struct OrbMarbleRippleShape: Shape {
    var lobes: Int = 6
    var amplitude: CGFloat = 0.05     // fraction of radius
    var rotation: Double = 0          // radians

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let segments = 120
        let lobeCount = Double(lobes)

        var path = Path()
        for i in 0...segments {
            let a = Double(i) / Double(segments) * 2 * Double.pi
            let wobble = 1 + Double(amplitude) * cos(lobeCount * a + rotation)
            let r = Double(radius) * wobble
            let point = CGPoint(x: Double(center.x) + r * cos(a), y: Double(center.y) + r * sin(a))
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Previews

#Preview("Marble - Idle") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbMarbleBubble(state: .idle, audioLevel: 0)
            .frame(width: 400, height: 400)
    }
}

#Preview("Marble - Listening") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbMarbleBubble(state: .listening, audioLevel: 0.6)
            .frame(width: 400, height: 400)
    }
}

#Preview("Marble - Responding") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbMarbleBubble(state: .responding, audioLevel: 0.5)
            .frame(width: 400, height: 400)
    }
}

#Preview("Marble - Interactive") {
    @Previewable @State var state: OrbState = .idle
    @Previewable @State var level: CGFloat = 0.4

    ZStack {
        AppColors.background.ignoresSafeArea()
        VStack(spacing: 16) {
            OrbMarbleBubble(state: state, audioLevel: level)
                .frame(width: 400, height: 400)
            Picker("State", selection: $state) {
                ForEach(OrbState.allCases) { orbState in
                    Text(orbState.displayName).tag(orbState)
                }
            }
            .pickerStyle(.segmented)
            Slider(value: $level, in: 0...1) {
                Text("Level")
            }
        }
        .padding()
    }
}
#endif
