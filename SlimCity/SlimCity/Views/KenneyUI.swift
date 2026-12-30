import SwiftUI

/// The Kenney UI skin (UI Pack Adventure, CC0): sliced panels, buttons, banners,
/// bars and the Chalkboard SE font. Every screen draws its chrome from here, so
/// the look can be tuned in one place. Image names are `kui_<kenney name>` in the
/// asset catalog; the source PNGs are in the git-ignored `Assets/` folder.
enum KUI {
    // MARK: Fonts

    static let regularName = "ChalkboardSE-Regular"
    static let boldName = "ChalkboardSE-Bold"

    static func font(_ size: CGFloat, bold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(bold ? boldName : regularName, size: size, relativeTo: style)
    }

    static let largeTitle = font(32, bold: true, relativeTo: .largeTitle)
    static let title = font(24, bold: true, relativeTo: .title2)
    static let headline = font(18, bold: true, relativeTo: .headline)
    static let body = font(16, relativeTo: .body)
    static let subheadline = font(15, relativeTo: .subheadline)
    static let footnote = font(13, relativeTo: .footnote)
    static let caption = font(11, relativeTo: .caption)
    static let button = font(17, bold: true, relativeTo: .body)

    // MARK: Colors

    /// Dark brown text on parchment.
    static let ink = Color(red: 0.36, green: 0.23, blue: 0.13)
    /// Faded ink for secondary lines.
    static let inkSoft = Color(red: 0.36, green: 0.23, blue: 0.13).opacity(0.7)
    /// Light text on the dark brown panels.
    static let cream = Color(red: 1.0, green: 0.96, blue: 0.87)
    static let danger = Color(red: 0.78, green: 0.25, blue: 0.22)
    /// The pack's sample background, behind full screens.
    static let sky = Color(red: 0.20, green: 0.60, blue: 0.86)
}

// MARK: - Panels

/// A sliced Kenney panel.
enum KPanelStyle {
    case parchment      // cream with a brown border
    case dark           // brown with a lighter border
    case framed         // parchment with metal corner brackets

    var image: String {
        switch self {
        case .parchment: return "kui_panel_brown"
        case .dark: return "kui_panel_brown_dark"
        case .framed: return "kui_panel_brown_corners_a"
        }
    }

    var inset: CGFloat { self == .framed ? 16 : 12 }
    var text: Color { self == .dark ? KUI.cream : KUI.ink }
}

struct KPanel: View {
    var style: KPanelStyle = .parchment

    var body: some View {
        Image(style.image)
            .resizable(capInsets: EdgeInsets(top: style.inset, leading: style.inset,
                                             bottom: style.inset, trailing: style.inset),
                       resizingMode: .stretch)
    }
}

extension View {
    /// Puts the view on a Kenney panel, with padding and the panel's text color.
    func kuiPanel(_ style: KPanelStyle = .parchment, padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .foregroundStyle(style.text)
            .tint(style.text)
            .background(KPanel(style: style))
    }

    /// The Kenney font and ink for a whole screen or sheet.
    func kuiText(_ color: Color = KUI.ink) -> some View {
        self.font(KUI.body).foregroundStyle(color).tint(color)
    }
}

// MARK: - Buttons

enum KButtonKind {
    case brown, red, grey

    var image: String {
        switch self {
        case .brown: return "kui_button_brown"
        case .red: return "kui_button_red"
        case .grey: return "kui_button_grey"
        }
    }

    var text: Color { self == .red ? .white : KUI.ink }
}

/// A Kenney button: a sliced button image under the label.
struct KButtonStyle: ButtonStyle {
    var kind: KButtonKind = .brown
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? KUI.subheadline.bold() : KUI.button)
            .foregroundStyle(kind.text)
            .lineLimit(1)
            .padding(.horizontal, compact ? 12 : 18)
            .padding(.vertical, compact ? 6 : 10)
            .frame(minHeight: compact ? 32 : 44)
            .background(
                Image(kind.image)
                    .resizable(capInsets: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10), resizingMode: .stretch))
            .offset(y: configuration.isPressed ? 2 : 0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == KButtonStyle {
    static var kui: KButtonStyle { KButtonStyle() }
    static var kuiRed: KButtonStyle { KButtonStyle(kind: .red) }
    static var kuiCompact: KButtonStyle { KButtonStyle(compact: true) }
}

/// A round Kenney icon button (badges, steppers, the close button).
struct KRoundButtonStyle: ButtonStyle {
    var size: CGFloat = 32
    var dark = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(dark ? KUI.cream : KUI.ink)
            .frame(width: size, height: size)
            .background(Image(dark ? "kui_round_brown_dark" : "kui_round_brown").resizable())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .contentShape(Circle())
    }
}

extension ButtonStyle where Self == KRoundButtonStyle {
    static var kuiRound: KRoundButtonStyle { KRoundButtonStyle() }
}

// MARK: - Banner, bar, checkbox, ring frame

/// The red hanging banner, for a dialog or sheet title.
struct KBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(KUI.headline)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 34)
            .padding(.top, 8).padding(.bottom, 14)
            .background(
                Image("kui_banner_hanging")
                    .resizable(capInsets: EdgeInsets(top: 0, leading: 30, bottom: 0, trailing: 30), resizingMode: .stretch))
    }
}

/// A Kenney progress bar: an empty track with a colored fill.
struct KProgressBar: View {
    let progress: Double
    var color: KBarColor = .green

    enum KBarColor: String { case green, blue, red }

    var body: some View {
        GeometryReader { geo in
            let p = min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                bar("kui_progress_transparent").opacity(0.9)
                    .background(Capsule().fill(KUI.ink.opacity(0.12)))
                if p > 0 {
                    bar("kui_progress_\(color.rawValue)")
                        .frame(width: max(geo.size.height, geo.size.width * p))
                }
            }
        }
        .frame(height: 16)
        .accessibilityValue("\(Int(min(max(progress, 0), 1) * 100))%")
    }

    private func bar(_ name: String) -> some View {
        Image(name).resizable(capInsets: EdgeInsets(top: 7, leading: 7, bottom: 7, trailing: 7), resizingMode: .stretch)
    }
}

/// A Kenney checkbox for a toggle.
struct KCheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                Image(configuration.isOn ? "kui_checkbox_brown_checked" : "kui_checkbox_brown_empty")
                    .resizable().frame(width: 28, height: 28)
                configuration.label
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
    }
}

/// The pack's brown ring, drawn around a resource ring in the header.
struct KRingFrame: View {
    var body: some View {
        Image("kui_minimap_ring_brown").resizable().scaledToFit().allowsHitTesting(false)
    }
}

// MARK: - Dialog

/// A Kenney modal dialog that replaces the system confirmation dialog: a dim
/// layer, a parchment panel with a banner title, a message and buttons.
struct KDialogAction {
    let title: String
    var kind: KButtonKind = .brown
    let action: () -> Void
}

struct KDialog: View {
    let title: String
    var message: String?
    let actions: [KDialogAction]
    /// Tapping outside the panel runs this (usually the same as the cancel action).
    var onDismiss: (() -> Void)?

    var body: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea()
                .onTapGesture { onDismiss?() }
            VStack(spacing: 0) {
                KBanner(text: title).zIndex(1)
                VStack(spacing: 14) {
                    if let message {
                        Text(message).font(KUI.body).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(spacing: 10) {
                        ForEach(Array(actions.enumerated()), id: \.offset) { _, a in
                            Button(a.title, action: a.action)
                                .buttonStyle(KButtonStyle(kind: a.kind))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.top, 22)
                .kuiPanel(.parchment, padding: 20)
                .padding(.top, -18)
            }
            .padding(.horizontal, 36)
        }
        .transition(.opacity)
    }
}

// MARK: - Popover

/// A Kenney popover: a parchment card under an anchor rect, kept on screen, with
/// a tap-anywhere layer behind it that dismisses. Replaces the system popover.
struct KPopover<Content: View>: View {
    let anchor: CGRect
    let container: CGSize
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var size: CGSize = .zero
    private let margin: CGFloat = 10

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.001).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
            content()
                .font(KUI.subheadline)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: min(320, container.width - 2 * margin), alignment: .leading)
                .kuiPanel(.parchment, padding: 14)
                .fixedSize()
                .background(GeometryReader { g in Color.clear.onAppear { size = g.size }.onChange(of: g.size) { _, s in size = s } })
                .offset(x: x, y: anchor.maxY + 6)
        }
        .frame(width: container.width, height: container.height, alignment: .topLeading)
    }

    private var x: CGFloat {
        let centered = anchor.midX - size.width / 2
        return min(max(centered, margin), container.width - size.width - margin)
    }
}
