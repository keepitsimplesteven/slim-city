import SwiftUI

/// Element ids the hints point at (R23.1). A view registers its frame with
/// `.hintTarget("id")`. The dialog box draws a pulsing outline on the frame whose
/// id matches the hint's `target` in the data file.
struct HintTargetsKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { first, _ in first }
    }
}

extension View {
    /// Adds this view's frame under `id`, keeping the ids of the views inside it.
    /// (`anchorPreference` would replace them, so a target on a group hid the
    /// targets of its children, such as each resource's popover anchor.)
    func hintTarget(_ id: String) -> some View {
        transformAnchorPreference(key: HintTargetsKey.self, value: .bounds) { targets, anchor in
            if targets[id] == nil { targets[id] = anchor }
        }
    }
}

/// A plain pulsing outline. Slot only: the owner styles it later.
struct PulsingOutline: View {
    @State private var on = false

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .stroke(lineWidth: 3)
            .opacity(on ? 1 : 0.25)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { on = true }
            }
            .allowsHitTesting(false)
    }
}
