import SwiftUI

#if DEBUG
/// Where the debug toggles (the ladybugs) sit: the screen's very bottom-right corner, as far in from
/// the right edge and from the bottom edge as the cards are from the sides
enum DebugCorner {
    /// The cards' side margin (the live screen's language boxes and chat bubbles, the setup cards)
    static let inset: CGFloat = 20
    /// The tallest a debug menu gets before its contents scroll: 40% of the live screen's menu as it
    /// was (377.67pt: Play demo conversation, the three dropdowns, ORB STATE, Restart), rounded
    static let menuMaxHeight: CGFloat = 151
}

extension View {
    /// A debug menu's contents scroll once they're taller than `DebugCorner.menuMaxHeight`; shorter
    /// menus keep their own height and don't bounce. Card styling goes after this, so it stays put.
    func debugMenuScrollable(hugsWidth: Bool = false) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            self
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: DebugCorner.menuMaxHeight)
        .fixedSize(horizontal: hugsWidth, vertical: true)
    }

    /// Pins a debug toggle, or the panel it opens, to the screen's bottom-right corner: past the safe
    /// area (the home indicator's strip included), `DebugCorner.inset` in from the right and bottom edges
    func debugCornerPinned() -> some View {
        padding(.trailing, DebugCorner.inset)
            .padding(.bottom, DebugCorner.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .ignoresSafeArea()
    }
}
#endif
