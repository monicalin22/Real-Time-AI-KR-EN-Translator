#if DEBUG
import SwiftUI

// MARK: - Explorations (explorations branch)
//
// The debug panel's dropdowns for switching between design explorations live: every version that
// was tried, grouped by when it was explored where that helps, with a check on the one showing now.
// The arrows step through them in order.

/// One option in an explorations dropdown
protocol ExplorationOption: Hashable, CaseIterable, Identifiable where AllCases: RandomAccessCollection {
    /// The name shown in the dropdown
    var title: String { get }
    /// The dropdown section it's listed under; nil lists the options plainly, without sections
    var era: String? { get }
}

struct ExplorationPicker<Option: ExplorationOption>: View {
    let label: String
    @Binding var selection: Option

    private var options: [Option] { Array(Option.allCases) }

    /// Sections in first-appearance order (a single nil when the options have no sections)
    private var eras: [String?] {
        options.reduce(into: [String?]()) { result, option in
            if !result.contains(option.era) { result.append(option.era) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(.white.opacity(0.5))

            HStack(spacing: 6) {
                Menu {
                    // A titled section per era, or one plain list; each row is a checkmark toggle
                    // (iOS drops section titles around inline pickers), and exactly one is on
                    ForEach(eras, id: \.self) { era in
                        if let era {
                            Section(era) { rows(in: era) }
                        } else {
                            rows(in: nil)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(selection.title)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(width: 176, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.12))
                    )
                }

                step(-1, systemImage: "chevron.left")
                step(1, systemImage: "chevron.right")
            }
        }
    }

    /// One section's rows, checked on the option showing now
    @ViewBuilder
    private func rows(in era: String?) -> some View {
        ForEach(options.filter { $0.era == era }) { option in
            Toggle(isOn: Binding(
                get: { selection == option },
                set: { isOn in
                    guard isOn else { return }
                    withAnimation(.easeInOut(duration: 0.35)) { selection = option }
                }
            )) {
                Text(option.title)
            }
        }
    }

    /// Previous / next option, wrapping around
    private func step(_ delta: Int, systemImage: String) -> some View {
        Button {
            guard let index = options.firstIndex(of: selection) else { return }
            let next = options[(index + delta + options.count) % options.count]
            withAnimation(.easeInOut(duration: 0.35)) {
                selection = next
            }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
    }
}

enum Explorations {
    /// The explorations branch keeps its screens clean: the layout tuners (home layout, pairing
    /// rulers, chat bubbles) are hidden, like the phone tester build (`hiddenAsLayoutTuner()`)
    static let hidesLayoutTuners = true
}

/// A launch argument's value (`-flag value`), for opening straight on an exploration in screenshots
func explorationLaunchValue(_ flag: String) -> String? {
    let args = ProcessInfo.processInfo.arguments
    guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
    return args[index + 1]
}
#endif
