#if DEBUG
import SwiftUI

/// Every orb look explored so far, for the ORB dropdown. Combination is what the app ships.
///
/// - Original · Feb. 2026: the three styles of the first build.
/// - New Siri · Sep. 2026: six candidates for a glassier, Siri-like orb (Explorations folder,
///   restored from the session that made them), and the merge that was picked (SiriGlassBubble).
/// - Reel · Oct. 2026: the Remotion reel's flowing-color orb, ported back into the app.
enum OrbExploration: String, ExplorationOption {
    case combination
    case organic
    case glass
    case author
    case marble
    case hybrid
    case evolve
    case canvas
    case liquidGlass
    case siriGlass
    case flow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .combination: return "Combination"
        case .organic: return "Organic"
        case .glass: return "Glass"
        case .author: return "Author"
        case .marble: return "Marble"
        case .hybrid: return "Hybrid"
        case .evolve: return "Evolve"
        case .canvas: return "Canvas"
        case .liquidGlass: return "Liquid glass"
        case .siriGlass: return "Siri glass"
        case .flow: return "Flow"
        }
    }

    var era: String? {
        switch self {
        case .combination, .organic, .glass: return "Original · Feb. 2026"
        case .author, .marble, .hybrid, .evolve, .canvas, .liquidGlass, .siriGlass: return "New Siri · Sep. 2026"
        case .flow: return "Reel · Oct. 2026"
        }
    }

    /// The Siri-style looks follow ORB STATE and the voice level themselves; the others pulse with my voice
    var followsOrbState: Bool {
        switch self {
        case .combination, .organic, .glass, .flow: return false
        case .author, .marble, .hybrid, .evolve, .canvas, .liquidGlass, .siriGlass: return true
        }
    }

    /// `-orbExploration marble` (raw value, any case), else `-siriGlass 1` / `-orbStyle …`, else Combination
    static var launchDefault: OrbExploration {
        if let name = explorationLaunchValue("-orbExploration")?.lowercased(),
           let match = allCases.first(where: { $0.rawValue.lowercased() == name }) {
            return match
        }
        if let raw = explorationLaunchValue("-siriGlass"), (raw as NSString).boolValue {
            return .siriGlass
        }
        switch BubbleStyle.launchDefault {
        case .organic: return .organic
        case .glass: return .glass
        case .combination: return .combination
        case .flow: return .flow
        }
    }
}

/// Draws the chosen orb exploration in the live screen's 400 x 400 orb container
struct OrbExplorationView: View {
    let exploration: OrbExploration
    var state: OrbState = .idle
    var audioLevel: CGFloat = 0

    var body: some View {
        Group {
            switch exploration {
            case .combination: CombinationBubble()
            case .organic: OrganicOnlyBubble()
            case .glass: GlassOnlyBubble()
            case .flow: CombinationBubble(flow: .launch)
            case .siriGlass: SiriGlassBubble(state: state, audioLevel: audioLevel)
            case .author: OrbAuthorBubble(state: state, audioLevel: audioLevel)
            case .marble: OrbMarbleBubble(state: state, audioLevel: audioLevel)
            case .hybrid: OrbHybridBubble(state: state, audioLevel: audioLevel)
            case .evolve: OrbEvolveBubble(state: state, audioLevel: audioLevel)
            case .canvas: OrbCanvasBubble(state: state, audioLevel: audioLevel)
            case .liquidGlass: OrbLiquidGlassBubble(state: state, audioLevel: audioLevel)
            }
        }
        // The COLOR SCHEME dropdown: the warm palette carried onto the chosen scheme
        .colorSchemeRemap()
    }
}
#endif
