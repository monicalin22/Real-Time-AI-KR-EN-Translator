#if DEBUG
import Observation
import SwiftUI

/// The app's color schemes, for the COLOR SCHEME dropdown (home screen and live screen). Coral is
/// what ships. The other three come from the welcome screens in the Figma file
/// "Dari — AI Korean English Translator":
///
/// - Daylight (frame 107:3473): cool white page, a periwinkle and lilac glow with a coral edge
/// - Iris (frame 107:3305): warm white page, a periwinkle, violet and magenta glow
/// - Night (frame 107:2924): charcoal page, an amber and coral glow, light text
///
/// The page takes the scheme's background and text (AppColors). The orb, the glow behind the pages
/// and the voice glow keep drawing in the warm palette; ColorSchemeRemap carries each warm hue onto
/// the scheme's gradient (deep coral end, orange middle, amber/peach end), so every orb
/// exploration takes the scheme without its own palette being edited.
enum ColorSchemeExploration: String, ExplorationOption {
    case coral
    case daylight
    case iris
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .coral: return "Coral"
        case .daylight: return "Daylight"
        case .iris: return "Iris"
        case .night: return "Night"
        }
    }

    /// One plain list: four schemes need no sections
    var era: String? { nil }

    var isDark: Bool { self == .night }

    /// The page behind everything
    var background: Color {
        switch self {
        case .coral: return Color(hex: "F2E6DA")
        case .daylight: return Color(hex: "FAFBFC")
        case .iris: return Color(hex: "FCFBF8")
        case .night: return Color(hex: "262624")
        }
    }

    /// What the warm palette becomes, sampled from the Figma glows: the deep coral end, the orange
    /// middle and the amber/peach end (nil: unchanged)
    var gradient: (deep: Color, middle: Color, light: Color)? {
        switch self {
        case .coral: return nil
        case .daylight: return (Color(hex: "F58A66"), Color(hex: "CF96D4"), Color(hex: "9DB2F0"))
        case .iris: return (Color(hex: "F02087"), Color(hex: "C77BE8"), Color(hex: "97AEF9"))
        case .night: return (Color(hex: "E0603F"), Color(hex: "ED8058"), Color(hex: "FEBE68"))
        }
    }
}

/// The explorations branch's choices that every screen reads. Observable, so views that read
/// AppColors redraw when the scheme changes; the scheme is remembered across launches
/// (`-colorScheme night` overrides it at launch).
@Observable
final class ExplorationStore {
    static let shared = ExplorationStore()

    private(set) var colorScheme: ColorSchemeExploration

    @ObservationIgnored private static let colorSchemeKey = "explorationColorScheme"

    private init() {
        let launch = explorationLaunchValue("-colorScheme").flatMap { ColorSchemeExploration(rawValue: $0.lowercased()) }
        let saved = UserDefaults.standard.string(forKey: Self.colorSchemeKey).flatMap(ColorSchemeExploration.init(rawValue:))
        colorScheme = launch ?? saved ?? .coral
    }

    func select(_ scheme: ColorSchemeExploration) {
        colorScheme = scheme
        UserDefaults.standard.set(scheme.rawValue, forKey: Self.colorSchemeKey)
    }

    /// For the COLOR SCHEME dropdowns
    var colorSchemeBinding: Binding<ColorSchemeExploration> {
        Binding(get: { self.colorScheme }, set: { self.select($0) })
    }
}

/// Explorations branch: Carries the warm palette (coral, orange, amber, peach) onto the chosen color
/// scheme's gradient, keeping each pixel's brightness and how saturated it is. Whites, greys and
/// cool colors pass through. Off (exactly unchanged) on Coral.
struct ColorSchemeRemap: ViewModifier {
    func body(content: Content) -> some View {
        let scheme = ExplorationStore.shared.colorScheme
        let gradient = scheme.gradient ?? (AppColors.gradientCoral, AppColors.gradientAmber, AppColors.gradientPeach)
        content.colorEffect(
            ShaderLibrary.colorSchemeRemap(.color(gradient.deep), .color(gradient.middle), .color(gradient.light)),
            isEnabled: scheme.gradient != nil
        )
    }
}

extension View {
    /// Recolors the warm orb / glow palette into the explorations branch's color scheme
    func colorSchemeRemap() -> some View {
        modifier(ColorSchemeRemap())
    }
}

/// Home screen (explorations branch): the ladybug opens a small panel with the COLOR SCHEME dropdown
struct HomeExplorationsPanel: View {
    @State private var isOpen = ProcessInfo.processInfo.arguments.contains("-explorationsPanel")

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if isOpen {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("EXPLORATIONS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { isOpen = false }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(Color.white.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                    ExplorationPicker(label: "COLOR SCHEME", selection: ExplorationStore.shared.colorSchemeBinding)
                }
                .padding(12)
                .fixedSize()
                .debugMenuScrollable(hugsWidth: true)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.black.opacity(0.78))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.1), lineWidth: 1))
                )
                .transition(.scale(scale: 0.85, anchor: .bottomTrailing).combined(with: .opacity))
            } else {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { isOpen = true }
                } label: {
                    Image(systemName: "ladybug.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.black.opacity(0.6)))
                }
                .buttonStyle(.plain)
            }
        }
        .debugCornerPinned()  // the screen's bottom-right corner, as far in as the cards
    }
}
#endif
