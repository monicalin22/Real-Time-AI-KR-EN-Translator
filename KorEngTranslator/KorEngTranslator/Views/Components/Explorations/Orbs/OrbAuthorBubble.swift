// MARK: - Orb exploration: “Author” (Sep 29, 2026)
//
// One of the six candidates from the “New Siri” orb exploration, restored on Nov 18, 2026 from the
// session that generated it (its scratch copy was gone). Its types were renamed from SiriGlass… to
// OrbAuthor… so it can sit next to the shipped SiriGlassBubble. Shown by the ORB dropdown in the live
// screen's debug panel on the explorations branch. Debug builds only.

#if DEBUG
import SwiftUI

// MARK: - Siri Glass Bubble
// The translator orb with the sheen / glassiness / rim light / specular "lens band" of the
// new Siri orb, while keeping our amorphous blob silhouette and coral-amber-peach palette.
//
// Everything is driven by one TimelineView clock. Each OrbState maps to a parameter set
// (OrbAuthorParams); on a state change we interpolate from the previous set to the new one
// over `transitionDuration`, so nothing snaps and no repeatForever animations pile up.
//
// Layer stack (bottom -> top):
//   glow -> ripple rings (listening) -> body gradient -> fresnel edge -> inner light
//   -> bloom (listening) -> specular lens band -> gloss -> sparkles -> dispersion strokes -> rim light

struct OrbAuthorBubble: View {
    var state: OrbState = .idle
    var audioLevel: CGFloat = 0

    @State private var clockStart = Date()
    @State private var previousState: OrbState = .idle
    @State private var stateChangedAt = Date.distantPast

    private let containerSize: CGFloat = 400
    private let orbSize: CGFloat = 222
    private let transitionDuration: TimeInterval = 0.5

    var body: some View {
        TimelineView(.animation) { context in
            let t = CGFloat(context.date.timeIntervalSince(clockStart))
            let raw = CGFloat(context.date.timeIntervalSince(stateChangedAt) / transitionDuration)
            let blend = OrbAuthorMath.smoothstep(min(max(raw, 0), 1))
            let params = OrbAuthorParams.lerp(.forState(previousState), .forState(state), blend)

            OrbAuthorScene(
                t: t,
                p: params,
                level: min(max(audioLevel, 0), 1),
                orbSize: orbSize
            )
        }
        .frame(width: containerSize, height: containerSize)
        .onChange(of: state) { oldValue, _ in
            previousState = oldValue
            stateChangedAt = Date()
        }
    }
}

// MARK: - Per-state parameters

struct OrbAuthorParams {
    var morphAmp: CGFloat        // blob bulge amplitude (fraction of radius)
    var morphSpeed: CGFloat      // rad/s
    var breatheAmp: CGFloat      // scale breathing amplitude
    var breatheRate: CGFloat     // rad/s
    var flowSpeed: CGFloat       // internal gradient flow rad/s
    var bandWidth: CGFloat       // lens band thickness (fraction of orb)
    var bandIntensity: CGFloat   // 0...1
    var bandDrift: CGFloat       // vertical drift amplitude (fraction of orb)
    var bandTilt: CGFloat        // degrees
    var bandPulse: CGFloat       // 0...1 speech-cadence width/intensity pulse
    var rim: CGFloat             // rim light intensity
    var glow: CGFloat            // outer glow opacity
    var bloom: CGFloat           // white-peach core bloom
    var ripple: CGFloat          // outward ring opacity
    var ripplePeriod: CGFloat    // seconds per ring cycle
    var sparkle: CGFloat         // sparkle opacity
    var levelScale: CGFloat      // how much audioLevel grows the orb
    var pulse: CGFloat           // rhythmic "speaking" scale pulse amount

    static func forState(_ s: OrbState) -> OrbAuthorParams {
        switch s {
        case .idle:
            return OrbAuthorParams(
                morphAmp: 0.05, morphSpeed: 0.9, breatheAmp: 0.015, breatheRate: 1.55, flowSpeed: 0.55,
                bandWidth: 0.15, bandIntensity: 0.85, bandDrift: 0.05, bandTilt: 3, bandPulse: 0,
                rim: 0.85, glow: 0.55, bloom: 0.0, ripple: 0.0, ripplePeriod: 1.6, sparkle: 0.0,
                levelScale: 0.0, pulse: 0.0)
        case .listening:
            return OrbAuthorParams(
                morphAmp: 0.10, morphSpeed: 2.3, breatheAmp: 0.03, breatheRate: 3.9, flowSpeed: 1.4,
                bandWidth: 0.11, bandIntensity: 0.75, bandDrift: 0.03, bandTilt: 2, bandPulse: 0,
                rim: 1.0, glow: 0.85, bloom: 0.6, ripple: 1.0, ripplePeriod: 1.4, sparkle: 1.0,
                levelScale: 0.08, pulse: 0.0)
        case .responding:
            return OrbAuthorParams(
                morphAmp: 0.075, morphSpeed: 1.6, breatheAmp: 0.02, breatheRate: 2.2, flowSpeed: 2.4,
                bandWidth: 0.13, bandIntensity: 1.0, bandDrift: 0.08, bandTilt: 5, bandPulse: 1.0,
                rim: 1.0, glow: 0.7, bloom: 0.2, ripple: 0.12, ripplePeriod: 1.1, sparkle: 0.25,
                levelScale: 0.05, pulse: 1.0)
        }
    }

    static func lerp(_ a: OrbAuthorParams, _ b: OrbAuthorParams, _ k: CGFloat) -> OrbAuthorParams {
        func m(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * k }
        return OrbAuthorParams(
            morphAmp: m(a.morphAmp, b.morphAmp), morphSpeed: m(a.morphSpeed, b.morphSpeed),
            breatheAmp: m(a.breatheAmp, b.breatheAmp), breatheRate: m(a.breatheRate, b.breatheRate),
            flowSpeed: m(a.flowSpeed, b.flowSpeed),
            bandWidth: m(a.bandWidth, b.bandWidth), bandIntensity: m(a.bandIntensity, b.bandIntensity),
            bandDrift: m(a.bandDrift, b.bandDrift), bandTilt: m(a.bandTilt, b.bandTilt), bandPulse: m(a.bandPulse, b.bandPulse),
            rim: m(a.rim, b.rim), glow: m(a.glow, b.glow), bloom: m(a.bloom, b.bloom),
            ripple: m(a.ripple, b.ripple), ripplePeriod: m(a.ripplePeriod, b.ripplePeriod),
            sparkle: m(a.sparkle, b.sparkle), levelScale: m(a.levelScale, b.levelScale), pulse: m(a.pulse, b.pulse))
    }
}

// MARK: - Scene (pure function of time + params)

private struct OrbAuthorScene: View {
    let t: CGFloat
    let p: OrbAuthorParams
    let level: CGFloat
    let orbSize: CGFloat

    // Palette
    private let deepCoral = AppColors.gradientCoral      // #FF7158
    private let goldenAmber = AppColors.gradientAmber    // #E8A84C
    private let warmPeach = AppColors.gradientPeach      // #FFC068
    private let coralOrange = Color(hex: "F38D52")
    private let edgeCoral = Color(hex: "D9573E")         // deeper coral for the fresnel edge
    private let white = Color(hex: "FEFEFE")

    // MARK: Derived motion

    private var bulges: (top: CGFloat, right: CGFloat, bottom: CGFloat, left: CGFloat) {
        let a = p.morphAmp, s = p.morphSpeed
        return (
            a * sin(t * s * 1.00 + 0.0),
            a * sin(t * s * 1.23 + 1.7),
            a * sin(t * s * 0.87 + 3.1),
            a * sin(t * s * 1.11 + 4.6)
        )
    }

    private var blob: AnimatableOrganicBlob {
        let b = bulges
        return AnimatableOrganicBlob(topBulge: b.top, rightBulge: b.right, bottomBulge: b.bottom, leftBulge: b.left)
    }

    /// Whole-orb scale: breathing + audio level + speech pulse
    private var orbScale: CGFloat {
        let breathe = 1 + p.breatheAmp * sin(t * p.breatheRate)
        let live = p.levelScale * level * (0.7 + 0.3 * sin(t * 19.0))
        // short 0.65s pulses, cadence like speech
        let pulseWave = pow(max(0, sin(t * 9.7)), 3) * 0.5 + pow(max(0, sin(t * 6.1 + 1.0)), 2) * 0.5
        let pulse = p.pulse * (0.012 + 0.03 * level) * pulseWave
        return breathe + live + pulse
    }

    private var flow: CGFloat { 0.5 + 0.5 * sin(t * p.flowSpeed) }

    private var bandPulseWave: CGFloat {
        // speech cadence: two incommensurate rhythms
        let w = 0.5 + 0.5 * sin(t * 14.0) * 0.6 + 0.5 * sin(t * 8.3 + 0.7) * 0.4
        return p.bandPulse * w * (0.35 + 0.65 * level)
    }

    // MARK: Body

    var body: some View {
        ZStack {
            outerGlow
            rippleRings
            orbGroup
                .scaleEffect(orbScale)
        }
        .drawingGroup()
    }

    // MARK: Outer glow

    private var outerGlow: some View {
        let breath = 0.8 + 0.2 * sin(t * p.breatheRate)
        return blob
            .fill(
                RadialGradient(
                    colors: [warmPeach.opacity(0.75), coralOrange.opacity(0.45), deepCoral.opacity(0.0)],
                    center: .center, startRadius: orbSize * 0.2, endRadius: orbSize * 0.72
                )
            )
            .frame(width: orbSize * 1.45, height: orbSize * 1.45)
            .blur(radius: 26)
            .opacity(p.glow * breath + level * 0.2)
            .scaleEffect(orbScale)
    }

    // MARK: Ripple rings (listening)

    private var rippleRings: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let phase = (t / p.ripplePeriod + CGFloat(i) / 3).truncatingRemainder(dividingBy: 1)
                let eased = OrbAuthorMath.easeOut(phase)
                let ringScale = 1.02 + 0.72 * eased
                let fade = pow(1 - phase, 1.6)
                OrbAuthorRippleShape(
                    lobes: 6,
                    amplitude: 0.035 + 0.02 * sin(t * 1.7 + CGFloat(i) * 2.1),
                    phase: t * 0.8 + CGFloat(i) * 1.1
                )
                .stroke(
                    LinearGradient(
                        colors: [white.opacity(0.95), warmPeach.opacity(0.9), coralOrange.opacity(0.7)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.8 - 1.2 * phase
                )
                .frame(width: orbSize, height: orbSize)
                .scaleEffect(ringScale * orbScale)
                .opacity(p.ripple * fade * 0.85)
            }
        }
    }

    // MARK: Orb group

    private var orbGroup: some View {
        ZStack {
            bodyGradient
            fresnelEdge
            innerLight
            bloom
            lensBand
            gloss
            sparkles
            dispersionStrokes
            rimLight
        }
        .frame(width: orbSize, height: orbSize)
    }

    private var bodyGradient: some View {
        let f = flow
        return blob
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: warmPeach, location: 0.0 + 0.10 * f),
                        .init(color: goldenAmber.opacity(0.95), location: 0.33 + 0.12 * f),
                        .init(color: coralOrange, location: 0.62 + 0.10 * f),
                        .init(color: deepCoral, location: 0.94)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .opacity(0.92)
    }

    /// Glass absorbs more light at grazing angles: deeper coral toward the silhouette edge.
    private var fresnelEdge: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: edgeCoral.opacity(0.0), location: 0.0),
                        .init(color: edgeCoral.opacity(0.0), location: 0.55),
                        .init(color: edgeCoral.opacity(0.38), location: 0.84),
                        .init(color: edgeCoral.opacity(0.78), location: 1.0)
                    ],
                    center: .center, startRadius: 0, endRadius: orbSize * 0.55
                )
            )
            .blendMode(.multiply)
    }

    /// Refracted light gathering in the upper-left interior.
    private var innerLight: some View {
        blob
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: white.opacity(0.55), location: 0.0),
                        .init(color: warmPeach.opacity(0.25), location: 0.45),
                        .init(color: white.opacity(0.0), location: 1.0)
                    ],
                    center: UnitPoint(x: 0.40, y: 0.36), startRadius: 0, endRadius: orbSize * 0.5
                )
            )
            .blendMode(.screen)
    }

    /// White-peach core that blooms while listening.
    private var bloom: some View {
        let breath = 0.85 + 0.15 * sin(t * 4.0)
        return Circle()
            .fill(
                RadialGradient(
                    colors: [white.opacity(0.95), warmPeach.opacity(0.6), warmPeach.opacity(0.0)],
                    center: .center, startRadius: 0, endRadius: orbSize * 0.36
                )
            )
            .frame(width: orbSize * 0.72, height: orbSize * 0.72)
            .blur(radius: 14)
            .opacity(min(1, p.bloom * breath + p.bloom * level * 0.3))
            .blendMode(.plusLighter)
            .mask(blob.frame(width: orbSize, height: orbSize))
    }

    /// The Siri "lens band": a bright horizontal specular streak across the middle,
    /// warm-white in the center, dispersing to coral / amber at its tapered tips.
    private var lensBand: some View {
        let pulse = bandPulseWave
        let width = orbSize * (p.bandWidth + 0.10 * pulse)
        let yDrift = orbSize * p.bandDrift * sin(t * 0.9 + 0.4) + orbSize * 0.02
        let tilt = p.bandTilt * sin(t * 0.7)
        let intensity = min(1, p.bandIntensity + 0.35 * pulse)
        let stops: [Gradient.Stop] = [
            .init(color: deepCoral.opacity(0.0), location: 0.0),
            .init(color: deepCoral.opacity(0.55), location: 0.08),
            .init(color: warmPeach.opacity(0.85), location: 0.22),
            .init(color: white.opacity(1.0), location: 0.42),
            .init(color: white.opacity(1.0), location: 0.58),
            .init(color: warmPeach.opacity(0.85), location: 0.78),
            .init(color: goldenAmber.opacity(0.55), location: 0.92),
            .init(color: goldenAmber.opacity(0.0), location: 1.0)
        ]
        return ZStack {
            // Soft halo of the band
            OrbAuthorLensBandShape(bow: 0.55)
                .fill(LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing))
                .frame(width: orbSize * 0.98, height: width * 1.9)
                .blur(radius: 7)
                .opacity(0.55 * intensity)
            // Crisp core streak
            OrbAuthorLensBandShape(bow: 0.35)
                .fill(LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing))
                .frame(width: orbSize * 0.985, height: width)
                .blur(radius: 1.2)
                .opacity(intensity)
        }
        .rotationEffect(.degrees(tilt))
        .offset(y: yDrift)
        .blendMode(.plusLighter)
        .mask(blob.frame(width: orbSize, height: orbSize))
    }

    /// Small hard-ish gloss in the upper-left, like a window reflection.
    private var gloss: some View {
        Ellipse()
            .fill(
                RadialGradient(
                    colors: [white.opacity(0.9), white.opacity(0.35), white.opacity(0.0)],
                    center: .center, startRadius: 0, endRadius: orbSize * 0.16
                )
            )
            .frame(width: orbSize * 0.30, height: orbSize * 0.16)
            .rotationEffect(.degrees(-28))
            .offset(x: -orbSize * 0.21, y: -orbSize * 0.27)
            .blur(radius: 3)
            .opacity(0.75 + 0.1 * sin(t * 1.3))
            .blendMode(.plusLighter)
    }

    /// Sparse twinkles while listening.
    private var sparkles: some View {
        ZStack {
            ForEach(0..<9, id: \.self) { i in
                let fi = CGFloat(i)
                let angle = fi * 2.399 + 0.6                        // golden-angle spread
                let radius = orbSize * (0.18 + 0.30 * (fi * 0.618).truncatingRemainder(dividingBy: 1))
                let twinkle = pow(max(0, sin(t * (2.2 + 0.3 * fi) + fi * 1.3)), 4)
                Circle()
                    .fill(white)
                    .frame(width: 2.2 + 1.2 * twinkle, height: 2.2 + 1.2 * twinkle)
                    .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                    .opacity(p.sparkle * twinkle * 0.9)
            }
        }
        .blendMode(.plusLighter)
    }

    /// Chromatic dispersion at the rim: a coral stroke nudged one way, an amber one the other.
    private var dispersionStrokes: some View {
        ZStack {
            blob
                .stroke(deepCoral.opacity(0.55 * p.rim), lineWidth: 1.2)
                .offset(x: -1.1, y: 0.7)
            blob
                .stroke(warmPeach.opacity(0.55 * p.rim), lineWidth: 1.2)
                .offset(x: 1.1, y: -0.7)
        }
        .blur(radius: 0.6)
    }

    /// Crisp rim light: brightest upper-left, second highlight lower-right, slowly shimmering.
    private var rimLight: some View {
        let spin = 10 * sin(t * 0.35)
        let r = p.rim
        return blob
            .stroke(
                AngularGradient(
                    stops: [
                        .init(color: white.opacity(0.55 * r), location: 0.00),
                        .init(color: white.opacity(0.90 * r), location: 0.12),   // lower-right
                        .init(color: white.opacity(0.20 * r), location: 0.30),
                        .init(color: white.opacity(0.35 * r), location: 0.48),
                        .init(color: white.opacity(1.00 * r), location: 0.63),   // upper-left
                        .init(color: white.opacity(0.75 * r), location: 0.72),
                        .init(color: white.opacity(0.30 * r), location: 0.88),
                        .init(color: white.opacity(0.55 * r), location: 1.00)
                    ],
                    center: .center,
                    angle: .degrees(spin)
                ),
                lineWidth: 1.6
            )
    }
}

// MARK: - Shapes

/// Closed scalloped ring: r(theta) = R * (1 + amplitude * sin(lobes * theta + phase))
struct OrbAuthorRippleShape: Shape {
    var lobes: Int = 6
    var amplitude: CGFloat = 0.04
    var phase: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let baseRadius = min(rect.width, rect.height) / 2
        let segments = 120
        var path = Path()
        for i in 0...segments {
            let theta = CGFloat(i) / CGFloat(segments) * 2 * .pi
            let r = baseRadius * (1 + amplitude * sin(CGFloat(lobes) * theta + phase))
            let point = CGPoint(x: center.x + r * cos(theta), y: center.y + r * sin(theta))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Symmetric lens: pointed tips at left/right, bowed top and bottom edges.
struct OrbAuthorLensBandShape: Shape {
    var bow: CGFloat = 0.4   // how far the control points overshoot the rect vertically

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let left = CGPoint(x: rect.minX, y: rect.midY)
        let right = CGPoint(x: rect.maxX, y: rect.midY)
        let over = rect.height * bow
        path.move(to: left)
        path.addCurve(
            to: right,
            control1: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY - over),
            control2: CGPoint(x: rect.maxX - rect.width * 0.28, y: rect.minY - over)
        )
        path.addCurve(
            to: left,
            control1: CGPoint(x: rect.maxX - rect.width * 0.28, y: rect.maxY + over),
            control2: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.maxY + over)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Math helpers

enum OrbAuthorMath {
    static func smoothstep(_ x: CGFloat) -> CGFloat {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }

    static func easeOut(_ x: CGFloat) -> CGFloat {
        let c = min(max(x, 0), 1)
        return 1 - (1 - c) * (1 - c)
    }
}

// MARK: - Previews

#Preview("Author - Idle") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbAuthorBubble(state: .idle, audioLevel: 0)
    }
}

#Preview("Author - Listening") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbAuthorBubble(state: .listening, audioLevel: 0.6)
    }
}

#Preview("Author - Responding") {
    ZStack {
        AppColors.background.ignoresSafeArea()
        OrbAuthorBubble(state: .responding, audioLevel: 0.6)
    }
}
#endif
