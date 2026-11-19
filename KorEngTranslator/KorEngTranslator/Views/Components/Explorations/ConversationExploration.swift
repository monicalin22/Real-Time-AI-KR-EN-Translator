#if DEBUG
import SwiftUI

/// The ways the live screen can show the conversation, for the CONVERSATION dropdown. Glass
/// bubbles are what the app ships; the other two are earlier mockups, built live.
///
/// - Glass bubbles: both sides as chat bubbles, partner left in outlined glass, me right in filled
///   glass; each bubble's big bottom row is this phone's language (ConversationChatView).
/// - Stacked caption: only the newest line, centered on the orb: what was said on top (smaller,
///   secondary), a hairline, then its translation (larger, primary).
/// - Side by side: only the newest line, split across the orb under the language boxes: the partner's
///   language on the left, mine on the right. The words just spoken are dark, the translation grey.
///   A hint above the mic points to the voice and honorifics settings.
enum ConversationExploration: String, ExplorationOption {
    case glassBubbles
    case stackedCaption
    case sideBySide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .glassBubbles: return "Glass bubbles"
        case .stackedCaption: return "Stacked caption"
        case .sideBySide: return "Side by side"
        }
    }

    var era: String? {
        switch self {
        case .glassBubbles: return "Current design"
        case .stackedCaption, .sideBySide: return "Earlier mockups"
        }
    }

    /// `-conversationStyle stackedCaption` (raw value, any case), else glass bubbles
    static var launchDefault: ConversationExploration {
        if let name = explorationLaunchValue("-conversationStyle")?.lowercased(),
           let match = allCases.first(where: { $0.rawValue.lowercased() == name }) {
            return match
        }
        return .glassBubbles
    }
}

/// The caption layouts (everything but glass bubbles): a full-screen layer centered on the orb
struct ConversationCaptionLayer: View {
    let style: ConversationExploration
    /// The newest bubble's worth of conversation (one speaker's turn)
    let turn: ConversationTurn?
    /// This phone speaks Korean
    let isKorean: Bool
    /// The mic's menu cards are up (the side-by-side hint gets out of their way)
    var isMicMenuOpen = false

    var body: some View {
        ZStack {
            switch style {
            case .glassBubbles:
                EmptyView()
            case .stackedCaption:
                StackedCaptionView(turn: turn)
            case .sideBySide:
                SideBySideCaptionView(turn: turn)
                if turn != nil && !isMicMenuOpen {
                    settingsHint
                        .transition(.opacity)
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: isMicMenuOpen)
    }

    /// Mockup copy: where the voice and honorifics settings are, just above the mic
    private var settingsHint: some View {
        VStack {
            Spacer()
            Text(isKorean ? "“…”를 눌러 목소리와 존댓말을 설정하세요" : "Tap “…” to adjust voice and honorific settings")
                .font(isKorean ? AppTypography.subtextKorean : AppTypography.subtext)
                .foregroundColor(AppColors.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.bottom, LiveLayoutTuning.shared.micBottom + 80 + 14)
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

/// What was said on top, a hairline, its translation below; the hairline sits on the orb's center
private struct StackedCaptionView: View {
    let turn: ConversationTurn?

    @AppStorage(ChatTextReveal.storageKey) private var revealRaw = ChatTextReveal.defaultStyle.rawValue
    private var reveal: ChatTextReveal { ChatTextReveal.resolved(revealRaw) }

    var body: some View {
        ZStack {
            if let turn {
                VStack(spacing: 0) {
                    // Top half: the original, resting on the hairline
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        if !turn.original.isEmpty {
                            RevealingText(text: turn.original, font: Self.font(turn.original, large: false),
                                          color: AppColors.secondaryText, lineSpacing: 2, reveal: reveal)
                        }
                    }
                    .frame(maxHeight: .infinity)

                    Rectangle()
                        .fill(AppColors.secondaryText.opacity(0.28))
                        .frame(width: 200, height: 1)
                        .padding(.vertical, 16)

                    // Bottom half: the translation, hanging from the hairline
                    VStack(spacing: 0) {
                        if !turn.translated.isEmpty {
                            RevealingText(text: turn.translated, font: Self.font(turn.translated, large: true),
                                          color: AppColors.primaryText, lineSpacing: 2, reveal: reveal)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .id(turn.id)
                .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: 0.45), value: turn?.id)
    }

    static func font(_ text: String, large: Bool) -> Font {
        if ChatFonts.isKorean(text) {
            return large ? AppTypography.b1Korean : AppTypography.b2Korean
        }
        return large ? AppTypography.b1 : AppTypography.b2
    }
}

/// The partner's language on the left, mine on the right (under the language boxes), across the orb
private struct SideBySideCaptionView: View {
    let turn: ConversationTurn?

    @AppStorage(ChatTextReveal.storageKey) private var revealRaw = ChatTextReveal.defaultStyle.rawValue
    private var reveal: ChatTextReveal { ChatTextReveal.resolved(revealRaw) }

    private static let columnWidth: CGFloat = 136

    var body: some View {
        ZStack {
            if let turn {
                let partnersWords = turn.side == .partner ? turn.original : turn.translated
                let myWords = turn.side == .me ? turn.original : turn.translated
                HStack(alignment: .center, spacing: 0) {
                    column(partnersWords, spoken: turn.side == .partner, alignment: .leading)
                    Spacer(minLength: 24)
                    column(myWords, spoken: turn.side == .me, alignment: .trailing)
                }
                .padding(.horizontal, 20)
                .id(turn.id)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: 0.45), value: turn?.id)
    }

    /// The words just spoken are dark and a touch larger; the translation is grey
    private func column(_ text: String, spoken: Bool, alignment: TextAlignment) -> some View {
        RevealingText(text: text, font: ChatFonts.font(for: text, main: spoken),
                      color: spoken ? AppColors.primaryText : AppColors.secondaryText,
                      lineSpacing: 3, reveal: reveal)
            .multilineTextAlignment(alignment)
            .frame(width: Self.columnWidth, alignment: alignment == .leading ? .leading : .trailing)
    }
}
#endif
