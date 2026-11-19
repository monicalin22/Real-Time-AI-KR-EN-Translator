// MARK: - Orb exploration: “Evolve” (Sep 29, 2026)
//
// One of the six candidates from the “New Siri” orb exploration, restored on Nov 18, 2026 from the
// session that generated it (its scratch copy was gone). Its types were renamed from SiriGlass… to
// OrbEvolve… so it can sit next to the shipped SiriGlassBubble. Shown by the ORB dropdown in the live
// screen's debug panel on the explorations branch. Debug builds only.

#if DEBUG
import SwiftUI

// MARK: - Siri Glass Bubble ("evolve" candidate)
//
// The CombinationBubble layer stack, evolved for the sheen, glassiness and crisp rim light of
// Apple's Siri orb while keeping our amorphous `AnimatableOrganicBlob` silhouette and the
// coral / amber / peach palette. Siri's rainbow dispersion is mapped to OUR palette:
// coral fringe on the left, amber/peach fringe on the right, warm white in the middle.
//
// Layer stack (bottom -> top). Every layer shares the same morphing blob silhouette.
//
//   1  outer glow halo      coral->peach linear, radial fade, slow rotation        (no blur)
//   2  ripples + sparkles   Canvas; scalloped rings emanate from the rim           (1 blur filter)
//   3  rim bloom            coral, slightly larger than the orb                    (blur 16)
//   4  glass middle         milky white body                                       (blur 5)
//   5  orb body             rotating peach / amber / coral linear gradient
//   6  interior light       radial white, offset up-left (translucent marble)
//   7  bloom core           white-peach centre, listening only
//   8  hemisphere shading   frosty top half, darker bottom half
//   9  fresnel edge         dark coral ring at the very edge
//  10  specular lens band   soft bloom copy + crisp band, masked to the blob       (blur 7)
//  11  top-left gloss       ShineShape bloom + crisp gloss ellipse                 (blur 7)
//  12  dispersion stroke    coral left / amber right, just outside the rim         (blur 1.6)
//  13  rim highlight        angular gradient stroke, brightest upper-left
//
// Motion: every animated quantity is a closed-form function of time. A per-state
// `OrbEvolveMotionProfile` only supplies AMPLITUDES (multipliers). On a state change the
// profile is cross-faded over 0.5s (smoothstep), so nothing ever snaps: oscillators keep
// their phase and only their amplitude retargets. `audioLevel` adds amplitude on top; at
// level 0 every state still visibly breathes / blooms / pulses.

struct OrbEvolveBubble: View {
    var state: OrbState = .idle
    var audioLevel: CGFloat = 0

    // MARK: Transition bookkeeping
    @State private var startDate = Date()
    @State private var fromProfile = OrbEvolveMotionProfile.profile(for: .idle)
    @State private var transitionStart: TimeInterval = -100   // far in the past = already settled

    // MARK: Constants
    private let containerSize: CGFloat = 400
    private let orbSize: CGFloat = 220
    private let transitionDuration: TimeInterval = 0.5

    // MARK: Body

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let t = context.date.timeIntervalSince(startDate)
            OrbEvolveOrbLayers(
                f: makeFrame(at: t),
                containerSize: containerSize,
                orbSize: orbSize
            )
        }
        .frame(width: containerSize, height: containerSize)
        .onChange(of: state) { oldState, _ in
            // Freeze whatever blend we are currently showing and retarget from there,
            // so a change mid-transition is still continuous.
            let now = Date().timeIntervalSince(startDate)
            fromProfile = blendedProfile(at: now, toward: oldState)
            transitionStart = now
        }
    }

    // MARK: Profile blending

    private func blendedProfile(at t: Double, toward target: OrbState) -> OrbEvolveMotionProfile {
        let targetProfile = OrbEvolveMotionProfile.profile(for: target)
        let raw = (t - transitionStart) / transitionDuration
        if raw >= 1 { return targetProfile }
        let u = max(0, raw)
        let s = u * u * (3 - 2 * u)   // smoothstep
        return OrbEvolveMotionProfile.lerp(fromProfile, targetProfile, s)
    }

    // MARK: Per-frame math

    private func makeFrame(at t: Double) -> OrbEvolveFrameValues {
        let p = blendedProfile(at: t, toward: state)
        let level = Double(min(max(audioLevel, 0), 1))
        let active = min(1, p.bloom + p.pulse)   // how "engaged" the orb is (listening / responding)

        func w(_ period: Double, _ phase: Double = 0) -> Double {
            sin(2 * Double.pi * t / period + phase)
        }
        func unit(_ period: Double, _ phase: Double = 0) -> Double {
            0.5 + 0.5 * w(period, phase)
        }

        // Speech-like cadence in 0...1: short ~0.6s bursts under a slower envelope.
        let burst = max(0, w(0.62))
        let speech = burst * burst * (0.6 + 0.4 * unit(2.9, 1.0))

        var f = OrbEvolveFrameValues()
        f.time = t

        // Scale: slow breathing (idle), level-driven swell + jitter (listening), rhythmic pulses (responding)
        let breath = p.breath * unit(4.0)
        let pulse = p.pulse * 0.045 * speech * (0.6 + 0.8 * level)
        let jitter = p.jitter * 0.012 * (0.35 + level) * w(1.0 / 7.3) * w(1.0 / 3.1)
        f.scale = CGFloat(1 + breath + p.levelScale * level + pulse + jitter)

        // Silhouette morph: slow base (same cadence family as CombinationBubble) + fast component
        let mb = p.morphBase
        let mf = p.morphFast
        let lv = 0.03 * level * active
        f.topBulge    = CGFloat(0.08 * mb * unit(6.4, 0.0) + mf * 0.050 * w(1.10, 0.3) + lv * w(0.45, 0.0))
        f.rightBulge  = CGFloat(0.10 * mb * unit(5.4, 1.7) + mf * 0.055 * w(0.95, 2.1) + lv * w(0.50, 1.5))
        f.bottomBulge = CGFloat(0.07 * mb * unit(7.0, 3.1) + mf * 0.050 * w(1.25, 4.0) + lv * w(0.42, 3.0))
        f.leftBulge   = CGFloat(0.09 * mb * unit(5.8, 4.6) + mf * 0.055 * w(1.05, 5.5) + lv * w(0.48, 4.5))

        // Body colour flow: slow 30s rotation (as before) + faster wobble while responding
        f.gradientAngle = Double.pi / 4 + 2 * Double.pi * t / 30 + p.colorFlow * 0.45 * w(2.2)
        f.gradientShift = CGFloat(0.06 * w(16) + p.colorFlow * 0.045 * w(1.15))

        // Glow
        f.glowOpacity = clamp01(p.glow * (0.85 + 0.15 * w(4.0)) + 0.2 * level * active)
        f.glowRotation = 360 * t / 30
        f.rimBloomOpacity = clamp01(0.26 + 0.16 * p.bloom * unit(1.4) + 0.18 * level * active)
        f.interiorLight = 1 + 0.1 * w(5.0)

        // Bloom core (listening)
        f.bloomOpacity = clamp01(p.bloom * (0.72 + 0.28 * w(1.4, -Double.pi / 2)) + 0.25 * level * p.bloom)

        // Specular lens band: idle drift, responding pulse + sweep
        let bandBase = orbSize * 0.115
        f.bandThickness = bandBase * CGFloat((1 + 0.12 * w(5.2)) * (1 + p.bandPulse * (0.35 * speech + 0.5 * level)))
        f.bandIntensity = clamp01(p.band * (0.9 + 0.1 * w(3.7)) * (1 + p.bandPulse * (0.25 * speech + 0.3 * level)))
        f.bandOffsetY = orbSize * CGFloat(0.05 * w(6.3) + p.bandSweep * 0.03 * w(1.9))
        f.bandOffsetX = orbSize * CGFloat(p.bandSweep * 0.10 * w(1.7, 0.7) * (0.7 + 0.6 * level))
        f.bandTilt = 3 * w(8.1) + p.bandSweep * 2.5 * w(1.3)
        f.bandBow = CGFloat(0.25 + 0.15 * w(7.4))

        // Gloss
        f.glossOpacity = clamp01(0.85 + 0.15 * w(6.0) + 0.1 * p.bloom)
        f.glossMorph = CGFloat(unit(10.0))

        // Rim light: slow rotation + fast shimmer
        f.rimAngle = 12 * w(9.0) + p.rimShimmer * 6 * w(0.9)
        f.rimOpacity = clamp01(p.rim * (0.85 + 0.15 * w(3.3)))
        f.dispersionOpacity = clamp01(0.62 + 0.15 * w(4.7) + 0.2 * level * active)

        // Ripples / sparkles
        f.rippleAmp = min(1.2, p.ripple * (0.8 + 0.5 * level))
        f.sparkleAmp = p.sparkle
        return f
    }

    private func clamp01(_ x: Double) -> Double {
        min(1, max(0, x))
    }
}

// MARK: - Motion Profile (per-state amplitudes)

struct OrbEvolveMotionProfile {
    var breath: Double        // slow 4s breathing amplitude (scale)
    var pulse: Double         // speech-cadence scale pulses (responding)
    var levelScale: Double    // scale gain from audioLevel
    var jitter: Double        // live jitter amplitude (scale)
    var morphBase: Double     // multiplier on the slow base morph
    var morphFast: Double     // extra fast morph amplitude
    var bloom: Double         // white-peach core (listening)
    var ripple: Double        // scalloped ripple rings
    var sparkle: Double       // sparkle particles
    var band: Double          // specular band base intensity
    var bandPulse: Double     // band width / intensity pulsing
    var bandSweep: Double     // band sweeping with speech cadence
    var colorFlow: Double     // extra fast colour flow inside the body
    var glow: Double          // outer glow strength
    var rimShimmer: Double    // fast rim shimmer amplitude
    var rim: Double           // rim highlight intensity

    static func profile(for state: OrbState) -> OrbEvolveMotionProfile {
        switch state {
        case .idle:
            // Calm: other person is talking / waiting.
            return OrbEvolveMotionProfile(
                breath: 0.03, pulse: 0, levelScale: 0, jitter: 0,
                morphBase: 1.0, morphFast: 0,
                bloom: 0, ripple: 0, sparkle: 0,
                band: 0.85, bandPulse: 0, bandSweep: 0,
                colorFlow: 0, glow: 0.65, rimShimmer: 0.35, rim: 0.85
            )
        case .listening:
            // User is speaking: bloom, ripples, sparkles, faster/larger morph, level-driven swell.
            return OrbEvolveMotionProfile(
                breath: 0.015, pulse: 0, levelScale: 0.08, jitter: 1,
                morphBase: 1.35, morphFast: 1,
                bloom: 1, ripple: 1, sparkle: 1,
                band: 0.75, bandPulse: 0.35, bandSweep: 0,
                colorFlow: 0.4, glow: 0.72, rimShimmer: 1.0, rim: 1.0
            )
        case .responding:
            // Translated speech playing: band pulses + sweeps, rhythmic scale pulses, faster colour flow.
            return OrbEvolveMotionProfile(
                breath: 0.01, pulse: 1, levelScale: 0.05, jitter: 0.4,
                morphBase: 1.1, morphFast: 0.45,
                bloom: 0.22, ripple: 0.12, sparkle: 0,
                band: 1.0, bandPulse: 1, bandSweep: 1,
                colorFlow: 1, glow: 0.7, rimShimmer: 1.2, rim: 1.0
            )
        }
    }

    static func lerp(_ a: OrbEvolveMotionProfile, _ b: OrbEvolveMotionProfile, _ u: Double) -> OrbEvolveMotionProfile {
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * u }
        return OrbEvolveMotionProfile(
            breath: mix(a.breath, b.breath),
            pulse: mix(a.pulse, b.pulse),
            levelScale: mix(a.levelScale, b.levelScale),
            jitter: mix(a.jitter, b.jitter),
            morphBase: mix(a.morphBase, b.morphBase),
            morphFast: mix(a.morphFast, b.morphFast),
            bloom: mix(a.bloom, b.bloom),
            ripple: mix(a.ripple, b.ripple),
            sparkle: mix(a.sparkle, b.sparkle),
            band: mix(a.band, b.band),
            bandPulse: mix(a.bandPulse, b.bandPulse),
            bandSweep: mix(a.bandSweep, b.bandSweep),
            colorFlow: mix(a.colorFlow, b.colorFlow),
            glow: mix(a.glow, b.glow),
            rimShimmer: mix(a.rimShimmer, b.rimShimmer),
            rim: mix(a.rim, b.rim)
        )
    }
}

// MARK: - Per-frame values handed to the layer stack

struct OrbEvolveFrameValues {
    var time: Double = 0
    var scale: CGFloat = 1

    var topBulge: CGFloat = 0
    var rightBulge: CGFloat = 0
    var bottomBulge: CGFloat = 0
    var leftBulge: CGFloat = 0

    var gradientAngle: Double = Double.pi / 4
    var gradientShift: CGFloat = 0

    var glowOpacity: Double = 0.5
    var glowRotation: Double = 0
    var rimBloomOpacity: Double = 0.4
    var interiorLight: Double = 1
    var bloomOpacity: Double = 0

    var bandIntensity: Double = 0.85
    var bandThickness: CGFloat = 25
    var bandOffsetX: CGFloat = 0
    var bandOffsetY: CGFloat = 0
    var bandTilt: Double = 0
    var bandBow: CGFloat = 0.25

    var glossOpacity: Double = 0.9
    var glossMorph: CGFloat = 0

    var rimAngle: Double = 0
    var rimOpacity: Double = 0.85
    var dispersionOpacity: Double = 0.6

    var rippleAmp: Double = 0
    var sparkleAmp: Double = 0
}

// MARK: - Palette (our colours only)

enum OrbEvolvePalette {
    static let coral = AppColors.gradientCoral            // #FF7158
    static let amber = AppColors.gradientAmber            // #E8A84C
    static let peach = AppColors.gradientPeach            // #FFC068
    static let coralOrange = Color(hex: "F38D52")         // mid-tone (as in CombinationBubble)
    static let edgeCoral = Color(hex: "D2492C")           // darker, more saturated coral for the fresnel edge
    static let white = Color(hex: "FEFEFE")
    static let warmWhite = Color(hex: "FFF4E6")
}

// MARK: - Layer stack

private struct OrbEvolveOrbLayers: View {
    let f: OrbEvolveFrameValues
    let containerSize: CGFloat
    let orbSize: CGFloat

    private typealias P = OrbEvolvePalette

    private var blob: AnimatableOrganicBlob {
        AnimatableOrganicBlob(
            topBulge: f.topBulge,
            rightBulge: f.rightBulge,
            bottomBulge: f.bottomBulge,
            leftBulge: f.leftBulge
        )
    }

    var body: some View {
        ZStack {
            glowHalo
            rippleCanvas
            orbStack
                .scaleEffect(f.scale)
        }
        .frame(width: containerSize, height: containerSize)
        .drawingGroup()
    }

    private var orbStack: some View {
        ZStack {
            rimBloom
            glassMiddle
            orbBody
            interiorLight
            bloomCore
            hemisphereShading
            fresnelEdge
            specularBand
            gloss
            dispersionStroke
            rimHighlight
        }
        .frame(width: containerSize, height: containerSize)
    }

    // MARK: 1 - Outer glow halo (fills the container, fades to 0 at its edge)

    private var glowHalo: some View {
        LinearGradient(
            stops: [
                .init(color: P.coral, location: 0.0),
                .init(color: P.peach, location: 1.0)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .frame(width: containerSize, height: containerSize)
        .mask(
            RadialGradient(
                stops: [
                    .init(color: Color.white, location: 0.0),
                    .init(color: Color.white.opacity(0.85), location: 0.42),
                    .init(color: Color.white.opacity(0.50), location: 0.58),
                    .init(color: Color.white.opacity(0.24), location: 0.72),
                    .init(color: Color.white.opacity(0.08), location: 0.87),
                    .init(color: Color.white.opacity(0.0), location: 1.0)
                ],
                center: .center,
                startRadius: 0,
                endRadius: containerSize / 2
            )
        )
        .rotationEffect(.degrees(f.glowRotation))
        .opacity(f.glowOpacity)
    }

    // MARK: 2 - Ripple rings + sparkles (Canvas, behind the orb)

    private var rippleCanvas: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let baseR = Double(orbSize) / 2 * Double(f.scale)
            let maxR = Double(containerSize) / 2 - 6
            let t = f.time

            if f.rippleAmp > 0.01 {
                let count = 4
                var rings: [(Path, Double)] = []
                rings.reserveCapacity(count)
                for i in 0..<count {
                    let raw = t / 1.4 + Double(i) / Double(count)
                    let p = raw - floor(raw)                                  // 0 at the rim, 1 fully expanded
                    let radius = min(baseR * (1.02 + 0.70 * p), maxR)         // rim -> ~1.7x diameter
                    let lobeAmp = 0.045 * (1 - 0.55 * p)                      // lobes soften as they travel
                    let phase = t * 0.35 + Double(i) * 0.9
                    let fadeIn = min(1, p * 8)
                    let alpha = f.rippleAmp * pow(1 - p, 1.4) * fadeIn
                    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                    let path = OrbEvolveRippleShape(lobes: 6, amplitude: lobeAmp, phase: phase).path(in: rect)
                    rings.append((path, alpha))
                }
                // Soft coral halo under each ring
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 3))
                    for (path, alpha) in rings {
                        layer.stroke(path, with: .color(P.coral.opacity(alpha * 0.32)), lineWidth: 5)
                    }
                }
                // Crisp warm-white line on top
                for (path, alpha) in rings {
                    context.stroke(path, with: .color(P.warmWhite.opacity(alpha * 0.65)), lineWidth: 1.2)
                }
            }

            if f.sparkleAmp > 0.01 {
                for s in OrbEvolveSparkle.all {
                    let tw = max(0, sin(t * s.freq + s.phase))
                    let tw3 = tw * tw * tw
                    let a = f.sparkleAmp * tw3
                    if a < 0.02 { continue }
                    let r = min(baseR * s.radius + 6 * sin(t * 0.5 + s.phase), maxR)
                    let pos = CGPoint(x: center.x + r * cos(s.angle), y: center.y + r * sin(s.angle))
                    let d = s.size * (0.6 + 0.4 * tw)
                    let rect = CGRect(x: pos.x - d / 2, y: pos.y - d / 2, width: d, height: d)
                    let tone: Color
                    switch s.tone {
                    case 0: tone = P.coral
                    case 1: tone = P.amber
                    default: tone = P.white
                    }
                    context.fill(Path(ellipseIn: rect), with: .color(tone.opacity(a)))
                }
            }
        }
        .frame(width: containerSize, height: containerSize)
    }

    // MARK: 3 - Rim bloom (soft coral glow hugging the silhouette)

    private var rimBloom: some View {
        blob
            .fill(P.coral)
            .frame(width: orbSize * 1.04, height: orbSize * 1.04)
            .blur(radius: 18)
            .opacity(f.rimBloomOpacity)
    }

    // MARK: 4 - Glass middle (milky body, as in CombinationBubble)

    private var glassMiddle: some View {
        blob
            .fill(P.white.opacity(0.22))
            .frame(width: orbSize, height: orbSize)
            .blur(radius: 5)
    }

    // MARK: 5 - Orb body (rotating linear gradient)

    private var orbBody: some View {
        let a = f.gradientAngle
        let dx = 0.62 * cos(a)
        let dy = 0.62 * sin(a)
        let s = f.gradientShift
        return blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: P.peach, location: 0.14 + s),
                        .init(color: P.amber.opacity(0.85), location: 0.31 + s),
                        .init(color: P.coralOrange.opacity(0.92), location: 0.45 + s),
                        .init(color: P.coral, location: 0.68 + s)
                    ],
                    startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                    endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
                )
            )
            .frame(width: orbSize, height: orbSize)
            .opacity(0.82)
    }

    // MARK: 6 - Interior light (lighter centre = translucent marble)

    private var interiorLight: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: P.white.opacity(0.5 * f.interiorLight), location: 0.0),
                        .init(color: P.white.opacity(0.26 * f.interiorLight), location: 0.38),
                        .init(color: P.white.opacity(0.0), location: 0.74)
                    ],
                    center: UnitPoint(x: 0.44, y: 0.42),
                    startRadius: 0,
                    endRadius: orbSize * 0.56
                )
            )
            .frame(width: orbSize, height: orbSize)
    }

    // MARK: 7 - Bloom core (listening)

    private var bloomCore: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: P.white, location: 0.0),
                        .init(color: P.warmWhite.opacity(0.9), location: 0.22),
                        .init(color: P.peach.opacity(0.45), location: 0.5),
                        .init(color: P.peach.opacity(0.0), location: 0.8)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: orbSize * 0.5
                )
            )
            .frame(width: orbSize, height: orbSize)
            .opacity(f.bloomOpacity)
    }

    // MARK: 8 - Hemisphere shading (frosty top, darker bottom)

    private var hemisphereShading: some View {
        blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: P.white.opacity(0.34), location: 0.0),
                        .init(color: P.white.opacity(0.14), location: 0.28),
                        .init(color: P.white.opacity(0.0), location: 0.5),
                        .init(color: P.edgeCoral.opacity(0.0), location: 0.58),
                        .init(color: P.edgeCoral.opacity(0.14), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: orbSize, height: orbSize)
    }

    // MARK: 9 - Fresnel edge (dark, saturated coral at the very edge)

    private var fresnelEdge: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: P.edgeCoral.opacity(0.0), location: 0.0),
                        .init(color: P.edgeCoral.opacity(0.0), location: 0.64),
                        .init(color: P.edgeCoral.opacity(0.12), location: 0.86),
                        .init(color: P.edgeCoral.opacity(0.42), location: 1.0)
                    ],
                    center: UnitPoint(x: 0.5, y: 0.53),
                    startRadius: 0,
                    endRadius: orbSize * 0.53
                )
            )
            .frame(width: orbSize, height: orbSize)
    }

    // MARK: 10 - Specular lens band (masked to the blob so its thin tips touch the rim)

    private var specularBand: some View {
        // Wide enough that BOTH tips always reach past the rim, even while sweeping sideways,
        // so the blob mask is what defines the tips (they always touch the rim).
        let width = orbSize * (1 + max(f.leftBulge, f.rightBulge)) + 8 + 2 * abs(f.bandOffsetX)
        let thickness = f.bandThickness
        let band = OrbEvolveLensBandShape(bow: f.bandBow)
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: P.coral.opacity(0.55), location: 0.0),    // coral fringe (left)
                        .init(color: P.peach.opacity(0.9), location: 0.1),
                        .init(color: P.warmWhite, location: 0.3),
                        .init(color: P.white, location: 0.5),
                        .init(color: P.warmWhite, location: 0.7),
                        .init(color: P.peach.opacity(0.9), location: 0.9),
                        .init(color: P.amber.opacity(0.55), location: 1.0)     // amber fringe (right)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        return ZStack {
            band
                .frame(width: width, height: thickness * 1.9)
                .blur(radius: 7)
                .opacity(0.65)
            band
                .frame(width: width, height: thickness)
        }
        .opacity(f.bandIntensity)
        .rotationEffect(.degrees(f.bandTilt))
        .offset(x: f.bandOffsetX, y: f.bandOffsetY)
        .frame(width: containerSize, height: containerSize)
        .mask(
            blob.frame(width: orbSize, height: orbSize)
        )
    }

    // MARK: 11 - Top-left gloss (ShineShape bloom + crisp gloss)

    private var gloss: some View {
        ZStack {
            ShineShape(morphAmount: f.glossMorph)
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: P.white.opacity(0.95), location: 0.0),
                            .init(color: P.white.opacity(0.5), location: 0.45),
                            .init(color: P.white.opacity(0.0), location: 1.0)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 36
                    )
                )
                .frame(width: 74, height: 34)
                .blur(radius: 7)
                .rotationEffect(.degrees(140.59))
                .offset(x: -orbSize * 0.20, y: -orbSize * 0.28)

            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [P.white, P.white.opacity(0.15)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 26, height: 8)
                .rotationEffect(.degrees(-38))
                .offset(x: -orbSize * 0.27, y: -orbSize * 0.32)
                .opacity(0.9)
        }
        .opacity(f.glossOpacity)
    }

    // MARK: 12 - Dispersion stroke (coral left / amber right, just outside the rim)

    private var dispersionStroke: some View {
        blob
            .stroke(
                AngularGradient(
                    stops: [
                        .init(color: P.amber.opacity(0.9), location: 0.0),
                        .init(color: P.peach.opacity(0.5), location: 0.1),
                        .init(color: P.peach.opacity(0.0), location: 0.28),
                        .init(color: P.coral.opacity(0.0), location: 0.38),
                        .init(color: P.coral.opacity(0.9), location: 0.5),
                        .init(color: P.coral.opacity(0.6), location: 0.6),
                        .init(color: P.coral.opacity(0.0), location: 0.76),
                        .init(color: P.amber.opacity(0.0), location: 0.88),
                        .init(color: P.amber.opacity(0.9), location: 1.0)
                    ],
                    center: .center,
                    angle: .degrees(f.rimAngle * 0.5)
                ),
                lineWidth: 3.5
            )
            .frame(width: orbSize + 4.5, height: orbSize + 4.5)
            .blur(radius: 2)
            .opacity(f.dispersionOpacity)
    }

    // MARK: 13 - Rim highlight (crisp, brightest upper-left, secondary lower-right)

    private var rimHighlight: some View {
        blob
            .stroke(
                AngularGradient(
                    stops: [
                        .init(color: P.white.opacity(0.5), location: 0.0),
                        .init(color: P.white.opacity(0.9), location: 0.125),   // lower-right
                        .init(color: P.white.opacity(0.3), location: 0.26),
                        .init(color: P.peach.opacity(0.35), location: 0.4),
                        .init(color: P.white.opacity(0.5), location: 0.52),
                        .init(color: P.white, location: 0.625),                // upper-left (brightest)
                        .init(color: P.white.opacity(0.85), location: 0.72),
                        .init(color: P.white.opacity(0.35), location: 0.86),
                        .init(color: P.white.opacity(0.5), location: 1.0)
                    ],
                    center: .center,
                    angle: .degrees(f.rimAngle)
                ),
                lineWidth: 1.5
            )
            .frame(width: orbSize + 1.5, height: orbSize + 1.5)
            .opacity(f.rimOpacity)
    }
}

// MARK: - Lens band shape
// A vesica-like band: thin pointed tips at the left/right edges, widest at the centre.
// `bow` (fraction of height) arcs the whole band upward at the centre for a lens-like curve.

struct OrbEvolveLensBandShape: Shape {
    var bow: CGFloat = 0.25

    var animatableData: CGFloat {
        get { bow }
        set { bow = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let midY = rect.midY
        let lift = bow * h
        let left = CGPoint(x: rect.minX, y: midY)
        let right = CGPoint(x: rect.maxX, y: midY)

        var path = Path()
        path.move(to: left)
        // Top edge
        path.addCurve(
            to: right,
            control1: CGPoint(x: rect.minX + w * 0.22, y: midY - h * 0.62 - lift),
            control2: CGPoint(x: rect.minX + w * 0.78, y: midY - h * 0.62 - lift)
        )
        // Bottom edge
        path.addCurve(
            to: left,
            control1: CGPoint(x: rect.minX + w * 0.78, y: midY + h * 0.62 - lift),
            control2: CGPoint(x: rect.minX + w * 0.22, y: midY + h * 0.62 - lift)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Ripple ring shape
// A scalloped ring: r(theta) = R * (1 + amplitude * cos(lobes * theta + phase)).

struct OrbEvolveRippleShape: Shape {
    var lobes: Int = 6
    var amplitude: Double = 0.05
    var phase: Double = 0

    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) / 2
        let steps = 72
        let k = Double(lobes)

        var path = Path()
        for i in 0...steps {
            let theta = Double(i) / Double(steps) * 2 * Double.pi
            let rr = r * CGFloat(1 + amplitude * cos(k * theta + phase))
            let point = CGPoint(x: cx + rr * CGFloat(cos(theta)), y: cy + rr * CGFloat(sin(theta)))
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

// MARK: - Sparkle particles (fixed pseudo-random layout, twinkle in time)

struct OrbEvolveSparkle {
    let angle: Double      // radians around the orb
    let radius: Double     // fraction of orb radius
    let freq: Double       // twinkle speed (rad/s)
    let phase: Double
    let size: Double       // pt
    let tone: Int          // 0 coral, 1 amber, 2 white

    static let all: [OrbEvolveSparkle] = [
        OrbEvolveSparkle(angle: 0.35, radius: 1.32, freq: 2.1, phase: 0.0, size: 2.2, tone: 2),
        OrbEvolveSparkle(angle: 0.95, radius: 1.62, freq: 1.6, phase: 1.3, size: 1.8, tone: 0),
        OrbEvolveSparkle(angle: 1.55, radius: 1.25, freq: 2.7, phase: 2.2, size: 2.0, tone: 1),
        OrbEvolveSparkle(angle: 2.10, radius: 1.70, freq: 1.9, phase: 0.6, size: 1.6, tone: 2),
        OrbEvolveSparkle(angle: 2.65, radius: 1.40, freq: 2.3, phase: 3.4, size: 2.4, tone: 0),
        OrbEvolveSparkle(angle: 3.20, radius: 1.58, freq: 1.4, phase: 1.9, size: 1.7, tone: 2),
        OrbEvolveSparkle(angle: 3.80, radius: 1.28, freq: 2.9, phase: 4.1, size: 2.1, tone: 1),
        OrbEvolveSparkle(angle: 4.30, radius: 1.66, freq: 1.7, phase: 0.9, size: 1.8, tone: 2),
        OrbEvolveSparkle(angle: 4.85, radius: 1.36, freq: 2.4, phase: 2.8, size: 2.3, tone: 0),
        OrbEvolveSparkle(angle: 5.35, radius: 1.55, freq: 1.5, phase: 5.0, size: 1.6, tone: 1),
        OrbEvolveSparkle(angle: 5.90, radius: 1.22, freq: 2.6, phase: 3.7, size: 2.0, tone: 2),
        OrbEvolveSparkle(angle: 0.65, radius: 1.74, freq: 1.3, phase: 4.6, size: 1.5, tone: 0),
        OrbEvolveSparkle(angle: 2.40, radius: 1.20, freq: 3.1, phase: 5.6, size: 1.9, tone: 2),
        OrbEvolveSparkle(angle: 4.60, radius: 1.48, freq: 2.0, phase: 1.1, size: 2.2, tone: 1)
    ]
}

// MARK: - Previews

#Preview("Evolve - Idle") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbEvolveBubble(state: .idle)
    }
}

#Preview("Evolve - Listening") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbEvolveBubble(state: .listening, audioLevel: 0.6)
    }
}

#Preview("Evolve - Responding") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbEvolveBubble(state: .responding, audioLevel: 0.5)
    }
}

#Preview("Evolve - Playground") {
    @Previewable @State var state: OrbState = .idle
    @Previewable @State var level: CGFloat = 0.4
    ZStack {
        AppColors.background.ignoresSafeArea()
        VStack(spacing: 16) {
            OrbEvolveBubble(state: state, audioLevel: level)
            Picker("State", selection: $state) {
                ForEach(OrbState.allCases) { s in
                    Text(s.displayName).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            Slider(value: $level, in: 0...1)
                .padding(.horizontal, 24)
        }
    }
}
#endif
