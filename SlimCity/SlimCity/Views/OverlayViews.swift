import SwiftUI
import SlimCityCore

/// Bottom carousel (R21): one entry per building with its current cost, or a
/// lock and the Hall level it needs. No effort number, no expanded grid.
struct BuildCarouselView: View {
    let viewModel: CityViewModel

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Build").font(KUI.title)
                Spacer()
                Button { viewModel.router.dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(KRoundButtonStyle(size: 30))
                    .accessibilityLabel("Close")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(viewModel.menu) { entry in
                        Button { viewModel.beginPlacement(entry.id) } label: {
                            VStack(spacing: 2) {
                                Text(entry.definition.displayName).font(KUI.subheadline.bold())
                                if let level = entry.lockedUntilLevel {
                                    Label("Hall level \(level)", systemImage: "lock.fill").font(KUI.caption)
                                } else {
                                    Text(ResourceText.cost(entry.cost))
                                        .font(KUI.caption.monospacedDigit())
                                }
                            }
                            .kuiPanel(.parchment, padding: 12)
                        }
                        .buttonStyle(.plain)
                        .disabled(entry.lockedUntilLevel != nil)
                        .opacity(entry.lockedUntilLevel != nil ? 0.55 : 1)
                    }
                }
                .padding(.vertical, 2)
            }
            if viewModel.scaffoldCapReached {
                Text(CityScreen.message(.tooManyScaffolds)).font(KUI.footnote)
            }
        }
        .kuiPanel(.dark, padding: 14)
    }
}

enum ResourceText {
    /// "wood 24  gold 30", whole numbers, only the resources that are in it.
    static func cost(_ bundle: ResourceBundle) -> String {
        ResourceType.allCases
            .filter { bundle[$0] > 0 }
            .map { "\($0.rawValue) \(bundle.display($0))" }
            .joined(separator: "  ")
    }
}

/// A resource's icon from the asset catalog. The image name is data
/// (`resources.<id>.icon`); the icons are the Kenney Board Game Icons (CC0).
struct ResourceIcon: View {
    let type: ResourceType
    let data: GameData
    var size: CGFloat = 18

    var body: some View {
        Image(data.rule(for: type)?.icon ?? "")
            .renderingMode(.template)
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Centered collected modal (R19): gains, food eaten, daily max, time since the
/// last collect. No build bars, no day ledger.
struct CollectedModalView: View {
    let payload: CollectedPayload
    let data: GameData
    let onDismiss: () -> Void

    var body: some View {
        let view = CollectedView.make(payload)
        VStack(spacing: 0) {
            KBanner(text: "Collected").zIndex(1)
            VStack(spacing: 10) {
                ForEach(view.gained, id: \.type) { entry in
                    HStack {
                        ResourceIcon(type: entry.type, data: data)
                        Text("+\(entry.amount) \(data.rule(for: entry.type)?.displayName ?? entry.type.rawValue)")
                            .font(KUI.headline)
                    }
                }
                if view.foodEaten > 0 { Label("Food eaten: \(view.foodEaten)", systemImage: "fork.knife") }
                ForEach(view.maxReached, id: \.self) { type in
                    Text("\(data.rule(for: type)?.displayName ?? type.rawValue.capitalized): \(CollectedView.maxReachedText)").font(KUI.footnote)
                }
                if let since = view.sinceLastText { Text(since).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
                Button("OK", action: onDismiss).buttonStyle(.kui).padding(.top, 4)
            }
            .padding(.top, 20)
            .frame(maxWidth: .infinity)
            .kuiPanel(.parchment, padding: 20)
            .padding(.top, -18)
        }
        .padding(40)
    }
}

/// The reusable dialog box (R23.8): text, an optional portrait, tap to continue.
/// Hint mode adds "Got it" and "Don't show tips".
struct DialogBox: View {
    let text: String
    var portrait: Image?
    var onContinue: (() -> Void)?
    var hint: (gotIt: () -> Void, tipsOff: () -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                if let portrait { portrait.resizable().scaledToFit().frame(width: 48, height: 48) }
                Text(text).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let hint {
                HStack(spacing: 10) {
                    Button("Got it", action: hint.gotIt).buttonStyle(.kui)
                    Button("Don't show tips", action: hint.tipsOff).buttonStyle(KButtonStyle(kind: .red, compact: true))
                }
            } else {
                Text("Tap to continue").font(KUI.caption).foregroundStyle(KUI.inkSoft)
            }
        }
        .kuiPanel(.framed, padding: 18)
        .contentShape(Rectangle())
        .onTapGesture { onContinue?() }
    }
}

/// The reusable bottom drawer (R24.5): rises to about half or two thirds of the
/// screen and holds whatever content it is given.
struct BottomDrawer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding()
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .presentationDetents([.fraction(0.5), .fraction(0.66)])
    }
}

/// Settings (R23.5): the "Show tips" switch and "Show all tips again". Nothing else.
struct SettingsView: View {
    let viewModel: CityViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Settings").font(KUI.title)
                Spacer()
                Button("Done") { viewModel.router.dismiss() }.buttonStyle(.kuiCompact)
            }
            Toggle(isOn: Binding(
                get: { viewModel.hintState.tipsOn },
                set: { viewModel.setTips($0) })) { Text("Show tips").font(KUI.headline) }
                .toggleStyle(KCheckboxToggleStyle())
            Button("Show all tips again") { viewModel.showAllTipsAgain() }.buttonStyle(.kui)
            Spacer(minLength: 0)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}

/// The notification ask, shown once in the drawer (R16.8).
struct NotificationAskView: View {
    let viewModel: CityViewModel

    var body: some View {
        BottomDrawer {
            VStack(spacing: 14) {
                Text("Get a ping when a build is ready or food runs short?")
                    .font(KUI.headline).multilineTextAlignment(.center)
                Button("Allow notifications") {
                    Task {
                        _ = await viewModel.requestNotifications?()
                        viewModel.notificationAskAnswered()
                    }
                }
                .buttonStyle(.kui)
                Button("Not now") { viewModel.notificationAskAnswered() }.buttonStyle(.kuiCompact)
            }
        }
    }
}

/// The first screen of a new install (R16.1): one screen, no skip, one button
/// that starts the Health ask. The text and button label come from the data script.
struct IntroView: View {
    let text: String
    let button: String
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            KBanner(text: "Slim City").zIndex(1)
            VStack(spacing: 18) {
                Text(text).multilineTextAlignment(.center).font(KUI.headline)
                Button(button, action: onContinue).buttonStyle(.kui)
            }
            .padding(.top, 18)
            .kuiPanel(.framed, padding: 24)
            .padding(.top, -18)
            Spacer()
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KUI.sky.ignoresSafeArea())
    }
}

/// The blocking screen when Health returns no data after the ask (R17.2).
struct BlockedView: View {
    var body: some View {
        VStack(spacing: 0) {
            KBanner(text: "Slim City needs Health access").zIndex(1)
            VStack(spacing: 12) {
                Image(systemName: "heart.slash").font(.largeTitle)
                Text("Check Settings > Health > Slim City, then come back.").multilineTextAlignment(.center)
            }
            .padding(.top, 18)
            .kuiPanel(.framed, padding: 24)
            .padding(.top, -18)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KUI.sky.ignoresSafeArea())
    }
}
