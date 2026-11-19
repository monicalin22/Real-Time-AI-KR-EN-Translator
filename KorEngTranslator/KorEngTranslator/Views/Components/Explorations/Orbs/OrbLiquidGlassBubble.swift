// MARK: - Orb exploration: “Liquid glass” (Sep 29, 2026)
//
// One of the six candidates from the “New Siri” orb exploration, restored on Nov 18, 2026 from the
// session that generated it (its scratch copy was gone). Its types were renamed from SiriGlass… to
// OrbLiquidGlass… so it can sit next to the shipped SiriGlassBubble. Shown by the ORB dropdown in the live
// screen's debug panel on the explorations branch. Debug builds only.

#if DEBUG
import SwiftUI

// MARK: - Siri Glass Bubble (Liquid Glass lens)
//
// A warm, translucent glass marble in the app's amorphous silhouette.
// The body is the iOS 26 Liquid Glass material (`glassEffect`) applied in an
// `AnimatableOrganicBlob`, sitting on top of morphing coral / amber / peach
// colour blobs. On top of the material we add the Siri specifics: a glassy
// fresnel edge, a frosty upper sheen, the bright horizontal specular lens band,
// a thin crisp rim light with coral/amber dispersion, a top-left gloss and a
// soft outer glow. Listening adds a white-peach bloom, scalloped ripple rings
// and sparse sparkles; responding drives the band and scale with a speech-like
// cadence.
//
// Motion is driven by ONE `TimelineView(.animation)`. A small clock object
// accumulates oscillator phases, so changing state only changes the *speed*
// of each oscillator: positions stay continuous and never snap. State weights
// and the audio level are exponentially smoothed (~0.5s to settle).
//
// Layer budget: 8 blurred layers, two `drawingGroup`s, one `Canvas`.
// The glass material is deliberately kept outside the drawing groups
// (backdrop effects do not survive rasterisation).

struct OrbLiquidGlassBubble: View {
    var state: OrbState = .idle
    var audioLevel: CGFloat = 0

    @State private var clock = OrbLiquidGlassClock()

    private let containerSize: CGFloat = 400
    private let orbSize: CGFloat = 220

    var body: some View {
        TimelineView(.animation) { context in
            let frame = clock.advance(to: context.date, target: state, level: audioLevel)
            OrbLiquidGlassOrbRenderer(frame: frame, orbSize: orbSize, containerSize: containerSize)
        }
        .frame(width: containerSize, height: containerSize)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Palette helpers

/// Linear RGB triple so colours can be blended per frame (Display P3, like `Color(hex:)`).
struct OrbLiquidGlassRGB {
    var r: Double
    var g: Double
    var b: Double

    static let coral = OrbLiquidGlassRGB(hex: 0xFF7158)      // AppColors.gradientCoral
    static let amber = OrbLiquidGlassRGB(hex: 0xE8A84C)      // AppColors.gradientAmber
    static let peach = OrbLiquidGlassRGB(hex: 0xFFC068)      // AppColors.gradientPeach
    static let terracotta = OrbLiquidGlassRGB(hex: 0xB85C38) // AppColors.terracotta
    static let white = OrbLiquidGlassRGB(hex: 0xFEFEFE)
    static let warmWhite = OrbLiquidGlassRGB(hex: 0xFFF5E8)

    init(r: Double, g: Double, b: Double) {
        self.r = r; self.g = g; self.b = b
    }

    init(hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    func mixed(with other: OrbLiquidGlassRGB, _ t: Double) -> OrbLiquidGlassRGB {
        let k = min(max(t, 0), 1)
        return OrbLiquidGlassRGB(r: r + (other.r - r) * k,
                            g: g + (other.g - g) * k,
                            b: b + (other.b - b) * k)
    }

    func color(_ opacity: Double = 1) -> Color {
        Color(.displayP3, red: r, green: g, blue: b, opacity: min(max(opacity, 0), 1))
    }
}

// MARK: - Per-frame parameters

/// Everything the renderer needs for one frame. Produced by `OrbLiquidGlassClock`.
struct OrbLiquidGlassFrame {
    // Silhouette
    var scale: CGFloat = 1
    var topBulge: CGFloat = 0
    var rightBulge: CGFloat = 0
    var bottomBulge: CGFloat = 0
    var leftBulge: CGFloat = 0

    // Interior colour flow (offsets are fractions of the orb diameter)
    var bodyRotation: Double = 0
    var flowCoral: CGSize = .zero
    var flowAmber: CGSize = .zero
    var flowPeach: CGSize = .zero

    // Specular lens band
    var bandOffsetY: CGFloat = 0        // fraction of orb diameter
    var bandTilt: Double = 0            // degrees
    var bandThickness: CGFloat = 0.15   // fraction of orb diameter at the widest point
    var bandBow: CGFloat = 0.1          // lens curvature
    var bandSkew: CGFloat = -0.08       // where the widest point sits (-left ... +right)
    var bandIntensity: Double = 0.85
    var bandHighlight: CGFloat = 0.45   // position of the hottest white along the band (0...1)

    // Rim light
    var rimAngle: Double = 0
    var rimIntensity: Double = 0.85

    // Glow / bloom / gloss
    var glowOpacity: Double = 0.45
    var bloom: Double = 0
    var glossIntensity: Double = 0.9

    // Listening ripples + sparkles
    var ripplePhase: Double = 0
    var rippleOpacity: Double = 0
    var rippleLobe: Double = 0.05
    var sparkle: Double = 0

    // Glass material tint
    var tint = OrbLiquidGlassRGB.peach
    var tintOpacity: Double = 0.35

    // State weights (for anything the renderer wants to blend itself)
    var idle: Double = 1
    var listening: Double = 0
    var responding: Double = 0

    var time: Double = 0
}

// MARK: - Clock

/// Accumulates oscillator phases between frames and blends per-state parameters.
/// It is a reference type on purpose: `TimelineView` re-evaluates the body every
/// frame and the clock keeps its phases continuous across state changes without
/// triggering SwiftUI state updates.
final class OrbLiquidGlassClock {
    private var lastDate: Date?
    private var weights = SIMD3<Double>(1, 0, 0)   // idle, listening, responding
    private var level: Double = 0
    private var time: Double = 0

    // Phases (radians unless noted)
    private var breath: Double = 0
    private var morph = SIMD4<Double>(0.0, 1.9, 3.7, 5.1)
    private var flow: Double = 0          // revolutions
    private var drift: Double = 0
    private var rim: Double = 0
    private var glow: Double = 0
    private var ripple: Double = 0        // cycles
    private var cadence: Double = 0
    private var cadenceMod: Double = 0

    func advance(to date: Date, target state: OrbState, level targetLevel: CGFloat) -> OrbLiquidGlassFrame {
        // Delta time, clamped so a pause never produces a jump.
        let dt: Double
        if let last = lastDate {
            dt = min(max(date.timeIntervalSince(last), 0), 1.0 / 20.0)
        } else {
            dt = 0
        }
        lastDate = date
        time += dt

        // Smooth state weights (~0.5s to reach 95%). Weights always sum to 1.
        let goal: SIMD3<Double>
        switch state {
        case .idle: goal = SIMD3<Double>(1, 0, 0)
        case .listening: goal = SIMD3<Double>(0, 1, 0)
        case .responding: goal = SIMD3<Double>(0, 0, 1)
        }
        weights += (goal - weights) * (1 - exp(-dt / 0.16))

        // Smooth the audio level: quick attack, slower release.
        let target = Double(min(max(targetLevel, 0), 1))
        let tau = target > level ? 0.05 : 0.22
        level += (target - level) * (1 - exp(-dt / tau))

        let wI = weights.x, wL = weights.y, wR = weights.z
        func mix(_ idle: Double, _ listening: Double, _ responding: Double) -> Double {
            wI * idle + wL * listening + wR * responding
        }

        let twoPi = 2 * Double.pi

        // Advance oscillators with state-blended rates.
        breath += twoPi * mix(0.25, 0.45, 0.35) * dt
        let morphSpeed = mix(1.0, 2.4, 1.7) * (1 + 0.5 * level * (wL + wR))
        morph += SIMD4<Double>(0.31, 0.37, 0.29, 0.34) * (twoPi * morphSpeed * dt)
        flow += mix(0.05, 0.11, 0.20) * (1 + 0.4 * level) * dt
        drift += twoPi * mix(0.12, 0.30, 0.25) * dt
        rim += twoPi * mix(0.08, 0.35, 0.20) * dt
        glow += twoPi * mix(0.20, 0.70, 0.50) * dt
        ripple += dt / 1.4
        cadenceMod += twoPi * 0.4 * dt
        cadence += twoPi * (1.45 + 0.35 * sin(cadenceMod)) * dt   // 0.55...0.9s pulses

        // Speech-like pulse envelope for the responding state.
        let env = pow(0.5 + 0.5 * sin(cadence), 2.6)
            * (0.6 + 0.4 * (0.5 + 0.5 * sin(cadenceMod * 2.7 + 1)))

        // Live jitter for listening (only amplitude depends on level).
        let jitter = (0.004 + 0.008 * level)
            * (0.6 * sin(time * twoPi * 7.3) + 0.4 * sin(time * twoPi * 11.1))

        var f = OrbLiquidGlassFrame()
        f.time = time
        f.idle = wI
        f.listening = wL
        f.responding = wR

        // Scale: breathing base, plus per-state amplitude.
        let breathAmp = mix(0.015, 0.020, 0.010)
        let breathScale = 1 + breathAmp * (0.5 + 0.5 * sin(breath))
        let listenScale = wL * (0.08 * level + jitter)
        let respondScale = wR * (0.035 + 0.06 * level) * env
        f.scale = CGFloat(breathScale * (1 + listenScale + respondScale))

        // Blob morph: two harmonics per control point, amplitude by state.
        let morphAmp = min(mix(0.04, 0.10, 0.07) + wL * 0.05 * level + wR * 0.03 * level * env, 0.15)
        func bulge(_ i: Int) -> CGFloat {
            let p = morph[i]
            return CGFloat(morphAmp * (0.65 * sin(p) + 0.35 * sin(1.83 * p + Double(i))))
        }
        f.topBulge = bulge(0)
        f.rightBulge = bulge(1)
        f.bottomBulge = bulge(2)
        f.leftBulge = bulge(3)

        // Interior colour flow.
        let fp = flow * twoPi
        let flowAmp = 0.10 * (1 + 0.5 * level * (wL + wR))
        f.bodyRotation = flow * 360 * 0.45
        f.flowCoral = CGSize(width: cos(fp) * flowAmp, height: sin(fp * 1.3 + 0.5) * flowAmp * 0.8)
        f.flowAmber = CGSize(width: cos(fp * 0.8 + 2.1) * flowAmp * 0.9, height: sin(fp * 1.1 + 1.7) * flowAmp)
        f.flowPeach = CGSize(width: cos(fp * 1.2 + 4.0) * flowAmp * 0.7, height: sin(fp * 0.9 + 3.1) * flowAmp * 0.7)

        // Specular lens band.
        f.bandOffsetY = CGFloat(mix(0.05, 0.06, 0.035) * sin(drift))
        f.bandTilt = mix(3, 5, 4) * sin(drift * 1.37 + 0.8)
        f.bandThickness = CGFloat(mix(0.15 + 0.025 * sin(drift * 0.8 + 2),
                                      0.12 + 0.02 * sin(drift * 1.6),
                                      0.10 + 0.15 * env))
        f.bandIntensity = mix(0.85 + 0.10 * sin(glow),
                              0.55 + 0.20 * level,
                              0.70 + 0.30 * env)
        f.bandSkew = CGFloat(mix(-0.08 + 0.04 * sin(drift * 0.6),
                                 -0.05 + 0.08 * sin(drift * 1.5),
                                 0.16 * sin(cadence * 0.5)))
        f.bandHighlight = CGFloat(mix(0.45 + 0.05 * sin(drift * 0.9 + 1),
                                      0.50,
                                      0.50 + 0.20 * sin(cadence * 0.5 + 1.2)))
        f.bandBow = CGFloat(mix(0.12 + 0.04 * sin(drift * 0.7), 0.10, 0.12 + 0.06 * env))

        // Rim light shimmer.
        f.rimAngle = mix(18, 40, 26) * sin(rim)
        f.rimIntensity = mix(0.85 + 0.15 * sin(rim * 2.3), 1.0, 0.85 + 0.15 * env)

        // Glow, bloom, gloss.
        f.glowOpacity = mix(0.42 + 0.10 * sin(glow),
                            0.70 + 0.22 * level + 0.06 * sin(glow),
                            0.50 + 0.25 * env)
        f.bloom = wL * (0.50 + 0.35 * level + 0.10 * (0.5 + 0.5 * sin(breath * 1.5))) + wR * 0.14 * env
        f.glossIntensity = 0.85 + 0.15 * sin(drift * 0.5)

        // Ripples + sparkles.
        f.ripplePhase = ripple
        f.rippleOpacity = wL * (0.80 + 0.20 * level) + wR * 0.08
        f.rippleLobe = mix(0.05, 0.06 + 0.02 * level, 0.03)
        f.sparkle = wL

        // Glass tint: peach at rest, warm white while listening, coral while responding.
        let idleTint = OrbLiquidGlassRGB.peach
        let listenTint = OrbLiquidGlassRGB.warmWhite
        let respondTint = OrbLiquidGlassRGB.coral.mixed(with: .peach, 0.35)
        f.tint = OrbLiquidGlassRGB(r: mix(idleTint.r, listenTint.r, respondTint.r),
                              g: mix(idleTint.g, listenTint.g, respondTint.g),
                              b: mix(idleTint.b, listenTint.b, respondTint.b))
        f.tintOpacity = mix(0.35, 0.45, 0.35 + 0.10 * env)

        return f
    }
}

// MARK: - Shapes

/// Horizontal lens-shaped specular band: pointed tips at the left/right edges,
/// widest near the middle, with a slight lens-like bow.
struct OrbLiquidGlassLensBandShape: Shape {
    var thickness: CGFloat   // vertical extent at the widest point, fraction of rect.height
    var bow: CGFloat         // 0 = straight; positive arcs the middle upward
    var skew: CGFloat        // -1...1 shifts the widest point left / right

    func path(in rect: CGRect) -> Path {
        let midY = rect.midY
        let w = rect.width
        // A symmetric cubic with controls at 0.28/0.72 peaks at 0.75 * control height.
        let half = thickness * rect.height * 0.5 / 0.75
        let bowY = bow * rect.height * 0.5
        let cx1 = rect.minX + w * (0.28 + skew * 0.25)
        let cx2 = rect.minX + w * (0.72 + skew * 0.25)
        let left = CGPoint(x: rect.minX, y: midY)
        let right = CGPoint(x: rect.maxX, y: midY)

        var path = Path()
        path.move(to: left)
        path.addCurve(to: right,
                      control1: CGPoint(x: cx1, y: midY - half - bowY),
                      control2: CGPoint(x: cx2, y: midY - half - bowY))
        path.addCurve(to: left,
                      control1: CGPoint(x: cx2, y: midY + half - bowY),
                      control2: CGPoint(x: cx1, y: midY + half - bowY))
        path.closeSubpath()
        return path
    }
}

/// Scalloped ring (default 6 lobes) used for the listening ripples.
struct OrbLiquidGlassRippleShape: Shape {
    var lobes: Int = 6
    var amplitude: Double = 0.06   // lobe depth as a fraction of the radius
    var rotation: Double = 0       // radians

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = Double(min(rect.width, rect.height) / 2)
        let segments = 96
        var path = Path()
        for i in 0...segments {
            let t = Double(i) / Double(segments) * 2 * Double.pi
            let k = 1 + amplitude * cos(Double(lobes) * t + rotation)
            let point = CGPoint(x: center.x + CGFloat(radius * k * cos(t)),
                                y: center.y + CGFloat(radius * k * sin(t)))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Renderer

/// Draws one frame. Pure function of `frame`; no state of its own.
struct OrbLiquidGlassOrbRenderer: View {
    let frame: OrbLiquidGlassFrame
    let orbSize: CGFloat
    let containerSize: CGFloat

    private var blob: AnimatableOrganicBlob {
        AnimatableOrganicBlob(topBulge: frame.topBulge,
                              rightBulge: frame.rightBulge,
                              bottomBulge: frame.bottomBulge,
                              leftBulge: frame.leftBulge)
    }

    private var d: CGFloat { orbSize }

    var body: some View {
        ZStack {
            rippleField                       // scalloped rings + sparkles (listening)
            outerGlow                         // soft warm halo beyond the rim

            ZStack {
                colourBody                    // morphing coral / amber / peach, clipped to the blob
                glassMaterial                 // Liquid Glass in the same blob shape
                glassOverlays                 // fresnel, frost, lens band, rim light, gloss, bloom
            }
            .scaleEffect(frame.scale)
        }
        .frame(width: containerSize, height: containerSize)
    }

    // MARK: Outer glow (1 blur)

    private var outerGlow: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: OrbLiquidGlassRGB.coral.color(0.60), location: 0.0),
                        .init(color: OrbLiquidGlassRGB.peach.color(0.40), location: 0.50),
                        .init(color: OrbLiquidGlassRGB.peach.color(0.0), location: 1.0)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: d * 0.70
                )
            )
            .frame(width: d * 1.34, height: d * 1.34)
            .blur(radius: 26)
            .opacity(frame.glowOpacity)
            .scaleEffect(frame.scale)
    }

    // MARK: Colour body under the glass (1 blur, drawingGroup)

    private var colourBody: some View {
        ZStack {
            // Base: the app's orb gradient in the blob silhouette.
            blob.fill(
                LinearGradient(
                    stops: [
                        .init(color: OrbLiquidGlassRGB.peach.color(), location: 0.0),
                        .init(color: OrbLiquidGlassRGB.amber.color(), location: 0.42),
                        .init(color: OrbLiquidGlassRGB.coral.color(), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // Drifting colour patches that flow around the interior.
            ZStack {
                Ellipse()
                    .fill(RadialGradient(colors: [OrbLiquidGlassRGB.coral.color(0.95), OrbLiquidGlassRGB.coral.color(0.0)],
                                         center: .center, startRadius: 0, endRadius: d * 0.42))
                    .frame(width: d * 0.95, height: d * 0.78)
                    .offset(x: d * (0.16 + frame.flowCoral.width), y: d * (0.18 + frame.flowCoral.height))

                Ellipse()
                    .fill(RadialGradient(colors: [OrbLiquidGlassRGB.amber.color(0.90), OrbLiquidGlassRGB.amber.color(0.0)],
                                         center: .center, startRadius: 0, endRadius: d * 0.40))
                    .frame(width: d * 0.85, height: d * 0.95)
                    .offset(x: d * (-0.20 + frame.flowAmber.width), y: d * (0.05 + frame.flowAmber.height))

                Ellipse()
                    .fill(RadialGradient(colors: [OrbLiquidGlassRGB.warmWhite.color(0.85), OrbLiquidGlassRGB.peach.color(0.55), OrbLiquidGlassRGB.peach.color(0.0)],
                                         center: .center, startRadius: 0, endRadius: d * 0.36))
                    .frame(width: d * 0.80, height: d * 0.70)
                    .offset(x: d * (0.02 + frame.flowPeach.width), y: d * (-0.20 + frame.flowPeach.height))
            }
            .rotationEffect(.degrees(frame.bodyRotation))
            .blur(radius: 14)

            // Listening bloom under the glass (the material softens it further).
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: OrbLiquidGlassRGB.white.color(1.0), location: 0.0),
                        .init(color: OrbLiquidGlassRGB.warmWhite.color(0.85), location: 0.40),
                        .init(color: OrbLiquidGlassRGB.peach.color(0.0), location: 1.0)
                    ],
                    center: .center, startRadius: 0, endRadius: d * 0.42))
                .frame(width: d * 0.84, height: d * 0.84)
                .opacity(frame.bloom)
        }
        .frame(width: d, height: d)
        .clipShape(blob)
        .drawingGroup()
    }

    // MARK: Liquid Glass material

    private var glassMaterial: some View {
        Color.clear
            .frame(width: d, height: d)
            .glassEffect(.regular.tint(frame.tint.color(frame.tintOpacity)), in: blob)
    }

    // MARK: Overlays on top of the glass (6 blurs, drawingGroup)

    private var glassOverlays: some View {
        ZStack {
            fresnelEdge
            lowerShade
            upperFrost
            lensBand
            topBloom
            rimDispersion
            rimGlow
            rimLight
            gloss
        }
        .frame(width: d + 24, height: d + 24)   // room for rim glow / gloss blur overflow
        .drawingGroup()
    }

    /// Wide blurred inner stroke: the edge reads darker and more saturated than the interior.
    private var fresnelEdge: some View {
        blob
            .stroke(OrbLiquidGlassRGB.coral.mixed(with: .terracotta, 0.45).color(0.85), lineWidth: d * 0.20)
            .blur(radius: d * 0.055)
            .frame(width: d, height: d)
            .clipShape(blob)
            .opacity(0.62)
    }

    /// Lower hemisphere sits a touch darker, like the Siri orb.
    private var lowerShade: some View {
        blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: OrbLiquidGlassRGB.terracotta.color(0.0), location: 0.50),
                        .init(color: OrbLiquidGlassRGB.terracotta.color(0.22), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: d, height: d)
    }

    /// Frosty fresnel sheen across the upper hemisphere.
    private var upperFrost: some View {
        blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: OrbLiquidGlassRGB.white.color(0.48), location: 0.0),
                        .init(color: OrbLiquidGlassRGB.white.color(0.18), location: 0.32),
                        .init(color: OrbLiquidGlassRGB.white.color(0.0), location: 0.58)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: d, height: d)
    }

    /// The Siri lens band: a soft bloom copy plus a crisp core, masked to the blob.
    private var lensBand: some View {
        let width = d * 1.04
        return ZStack {
            OrbLiquidGlassLensBandShape(thickness: frame.bandThickness * 1.9, bow: frame.bandBow, skew: frame.bandSkew)
                .fill(bandGradient(intensity: frame.bandIntensity * 0.55))
                .frame(width: width, height: d)
                .blur(radius: 16)

            OrbLiquidGlassLensBandShape(thickness: frame.bandThickness, bow: frame.bandBow, skew: frame.bandSkew)
                .fill(bandGradient(intensity: frame.bandIntensity))
                .frame(width: width, height: d)
                .blur(radius: 1.6)
        }
        .rotationEffect(.degrees(frame.bandTilt))
        .offset(y: frame.bandOffsetY * d)
        .frame(width: d, height: d)
        .mask { blob.frame(width: d, height: d) }
    }

    /// Horizontal gradient along the band: coral fringe on the left, amber fringe on the
    /// right (our palette's take on Siri's chromatic dispersion), warm white in the middle.
    private func bandGradient(intensity: Double) -> LinearGradient {
        let hl = Double(min(max(frame.bandHighlight, 0.35), 0.65))
        return LinearGradient(
            stops: [
                .init(color: OrbLiquidGlassRGB.coral.color(0.70 * intensity), location: 0.00),
                .init(color: OrbLiquidGlassRGB.coral.color(0.90 * intensity), location: 0.04),
                .init(color: OrbLiquidGlassRGB.peach.color(0.95 * intensity), location: 0.12),
                .init(color: OrbLiquidGlassRGB.warmWhite.color(1.00 * intensity), location: hl - 0.20),
                .init(color: OrbLiquidGlassRGB.white.color(1.00 * intensity), location: hl),
                .init(color: OrbLiquidGlassRGB.warmWhite.color(1.00 * intensity), location: hl + 0.20),
                .init(color: OrbLiquidGlassRGB.peach.color(0.90 * intensity), location: 0.88),
                .init(color: OrbLiquidGlassRGB.amber.color(0.85 * intensity), location: 0.96),
                .init(color: OrbLiquidGlassRGB.amber.color(0.60 * intensity), location: 1.00)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// Listening: the core blooms white-peach on top of the glass as well.
    private var topBloom: some View {
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: OrbLiquidGlassRGB.white.color(1.0), location: 0.0),
                        .init(color: OrbLiquidGlassRGB.warmWhite.color(0.85), location: 0.35),
                        .init(color: OrbLiquidGlassRGB.peach.color(0.30), location: 0.70),
                        .init(color: OrbLiquidGlassRGB.peach.color(0.0), location: 1.0)
                    ],
                    center: .center, startRadius: 0, endRadius: d * 0.42
                )
            )
            .frame(width: d * 0.84, height: d * 0.84)
            .blur(radius: 8)
            .opacity(frame.bloom * 0.9)
    }

    /// Chromatic dispersion on the rim: warm coral fringe on the left, amber on the right.
    private var rimDispersion: some View {
        ZStack {
            blob
                .stroke(
                    AngularGradient(
                        stops: [
                            .init(color: OrbLiquidGlassRGB.coral.color(0.0), location: 0.00),
                            .init(color: OrbLiquidGlassRGB.coral.color(0.0), location: 0.30),
                            .init(color: OrbLiquidGlassRGB.coral.color(0.9), location: 0.50),
                            .init(color: OrbLiquidGlassRGB.coral.color(0.0), location: 0.70),
                            .init(color: OrbLiquidGlassRGB.coral.color(0.0), location: 1.00)
                        ],
                        center: .center,
                        angle: .degrees(frame.rimAngle * 0.5)
                    ),
                    lineWidth: 1.3
                )
                .offset(x: -0.9)

            blob
                .stroke(
                    AngularGradient(
                        stops: [
                            .init(color: OrbLiquidGlassRGB.amber.color(0.9), location: 0.00),
                            .init(color: OrbLiquidGlassRGB.amber.color(0.0), location: 0.22),
                            .init(color: OrbLiquidGlassRGB.amber.color(0.0), location: 0.78),
                            .init(color: OrbLiquidGlassRGB.amber.color(0.9), location: 1.00)
                        ],
                        center: .center,
                        angle: .degrees(frame.rimAngle * 0.5)
                    ),
                    lineWidth: 1.3
                )
                .offset(x: 0.9)
        }
        .frame(width: d, height: d)
        .opacity(0.75 * frame.rimIntensity)
    }

    /// Angular gradient: brightest upper-left, secondary lower-right, dim in between.
    private func rimStops(_ intensity: Double) -> [Gradient.Stop] {
        let w = OrbLiquidGlassRGB.white
        return [
            .init(color: w.color(0.55 * intensity), location: 0.000),
            .init(color: w.color(0.95 * intensity), location: 0.125),   // lower-right
            .init(color: w.color(0.25 * intensity), location: 0.300),
            .init(color: w.color(0.08 * intensity), location: 0.400),
            .init(color: w.color(0.35 * intensity), location: 0.500),
            .init(color: w.color(1.00 * intensity), location: 0.625),   // upper-left
            .init(color: w.color(0.50 * intensity), location: 0.750),
            .init(color: w.color(0.12 * intensity), location: 0.875),
            .init(color: w.color(0.55 * intensity), location: 1.000)
        ]
    }

    /// Soft halo hugging the rim.
    private var rimGlow: some View {
        blob
            .stroke(AngularGradient(stops: rimStops(frame.rimIntensity), center: .center, angle: .degrees(frame.rimAngle)),
                    lineWidth: 3.5)
            .frame(width: d, height: d)
            .blur(radius: 3)
            .opacity(0.6)
    }

    /// Thin crisp rim light.
    private var rimLight: some View {
        blob
            .stroke(AngularGradient(stops: rimStops(frame.rimIntensity), center: .center, angle: .degrees(frame.rimAngle)),
                    lineWidth: 1.5)
            .frame(width: d, height: d)
    }

    /// Small top-left gloss: a soft streak plus a hot spot.
    private var gloss: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [OrbLiquidGlassRGB.white.color(0.95), OrbLiquidGlassRGB.white.color(0.0)],
                                     center: .center, startRadius: 0, endRadius: d * 0.15))
                .frame(width: d * 0.30, height: d * 0.13)
                .rotationEffect(.degrees(-38))
                .offset(x: -d * 0.20, y: -d * 0.30)
                .blur(radius: 5)

            Circle()
                .fill(RadialGradient(colors: [OrbLiquidGlassRGB.white.color(1.0), OrbLiquidGlassRGB.white.color(0.0)],
                                     center: .center, startRadius: 0, endRadius: 5))
                .frame(width: 10, height: 10)
                .offset(x: -d * 0.27, y: -d * 0.34)
        }
        .opacity(0.9 * frame.glossIntensity)
    }

    // MARK: Ripples + sparkles (Canvas)

    private var rippleField: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let scaleClamp: Double = Double(min(frame.scale, 1.06))
            let baseRadius: Double = Double(d) * 0.5 * scaleClamp * 1.02
            let maxRadius: Double = Double(min(size.width, size.height)) * 0.5 - 4
            if frame.rippleOpacity > 0.01 {
                drawRipples(in: &ctx, center: center, baseRadius: baseRadius, maxRadius: maxRadius)
            }
            if frame.sparkle > 0.01 {
                drawSparkles(in: &ctx, center: center, baseRadius: baseRadius)
            }
        }
        .frame(width: containerSize, height: containerSize)
    }

    /// 3-4 scalloped rings emanating from the rim to ~1.66x and fading out.
    private func drawRipples(in ctx: inout GraphicsContext, center: CGPoint, baseRadius: Double, maxRadius: Double) {
        let lobeMax: Double = 1 + frame.rippleLobe * 1.1
        let maxExpand: Double = min(1.66, maxRadius / (baseRadius * lobeMax))
        for i in 0..<4 {
            let phase: Double = frame.ripplePhase + Double(i) * 0.25
            let p: Double = phase.truncatingRemainder(dividingBy: 1)
            let eased: Double = 1 - (1 - p) * (1 - p)
            let r: Double = baseRadius * (1 + (maxExpand - 1) * eased)
            let fadeIn: Double = min(1, p / 0.08)
            let alpha: Double = frame.rippleOpacity * pow(1 - p, 1.7) * fadeIn
            let lobe: Double = frame.rippleLobe * (0.45 + 0.55 * p)
            let cr = CGFloat(r)
            let rect = CGRect(x: center.x - cr, y: center.y - cr, width: cr * 2, height: cr * 2)
            let rotation: Double = frame.ripplePhase * 0.5 + Double(i) * 0.35
            let path = OrbLiquidGlassRippleShape(lobes: 6, amplitude: lobe, rotation: rotation).path(in: rect)
            let toPeach: Double = min(1, p * 1.6)
            let toCoral: Double = max(0, (p - 0.45) * 1.6)
            let tint = OrbLiquidGlassRGB.warmWhite.mixed(with: .peach, toPeach).mixed(with: .coral, toCoral)
            let haloWidth = CGFloat(6 - 3 * p)
            let coreWidth = CGFloat(1.8 - 1.0 * p)
            ctx.stroke(path, with: .color(tint.color(alpha * 0.22)), lineWidth: haloWidth)
            ctx.stroke(path, with: .color(tint.color(alpha)), lineWidth: coreWidth)
        }
    }

    /// Sparse twinkling particles around the orb while listening.
    private func drawSparkles(in ctx: inout GraphicsContext, center: CGPoint, baseRadius: Double) {
        let t: Double = frame.time
        for i in 0..<16 {
            let n = Double(i)
            let angle: Double = n * 2.399963 + t * 0.05
            let ringFrac: Double = (n * 0.618).truncatingRemainder(dividingBy: 1)
            let radius: Double = baseRadius * (1.12 + 0.55 * ringFrac) + 6 * sin(t * 0.5 + n)
            let rateFrac: Double = (n * 0.37).truncatingRemainder(dividingBy: 1)
            let rate: Double = (2.0 + rateFrac * 2.5) * 3.0
            let twinkleBase: Double = 0.5 + 0.5 * sin(t * rate + n * 1.7)
            let twinkle: Double = twinkleBase * twinkleBase * twinkleBase
            let alpha: Double = twinkle * frame.sparkle * 0.9
            if alpha <= 0.02 { continue }
            let px = center.x + CGFloat(radius * cos(angle))
            let py = center.y + CGFloat(radius * sin(angle))
            let core = CGFloat(1.2 + 1.6 * twinkle)
            let halo = core * 3
            let haloRect = CGRect(x: px - halo / 2, y: py - halo / 2, width: halo, height: halo)
            let coreRect = CGRect(x: px - core / 2, y: py - core / 2, width: core, height: core)
            ctx.fill(Path(ellipseIn: haloRect), with: .color(OrbLiquidGlassRGB.peach.color(alpha * 0.25)))
            ctx.fill(Path(ellipseIn: coreRect), with: .color(OrbLiquidGlassRGB.white.color(alpha)))
        }
    }
}

// MARK: - Previews

#Preview("Liquid glass - Interactive") {
    OrbLiquidGlassPreviewHarness()
}

#Preview("Liquid glass - Idle") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbLiquidGlassBubble(state: .idle, audioLevel: 0)
    }
}

#Preview("Liquid glass - Listening") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbLiquidGlassBubble(state: .listening, audioLevel: 0.6)
    }
}

#Preview("Liquid glass - Responding") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbLiquidGlassBubble(state: .responding, audioLevel: 0.5)
    }
}

private struct OrbLiquidGlassPreviewHarness: View {
    @State private var state: OrbState = .idle
    @State private var level: CGFloat = 0

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 16) {
                OrbLiquidGlassBubble(state: state, audioLevel: level)
                    .frame(width: 400, height: 400)

                Picker("State", selection: $state) {
                    ForEach(OrbState.allCases) { s in
                        Text(s.displayName).tag(s)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("Level")
                    Slider(value: $level, in: 0...1)
                    Text(level, format: .number.precision(.fractionLength(2)))
                        .monospacedDigit()
                }
            }
            .padding()
        }
    }
}
#endif
