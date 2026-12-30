import SwiftUI
import SlimCityCore

/// Draws what the `Router` says is showing (D9). Sheets (building sheet,
/// Settings, the drawer) are `RouteSheets`. The carousel is drawn by the screen's
/// footer. Everything that covers the city (first run, header popovers,
/// collected modal, dialog box, blocked screen) is `RouteOverlays`. Sheets keep
/// the system sheet for its drag and detents, on a Kenney parchment background.
struct RouteSheets: ViewModifier {
    let viewModel: CityViewModel
    private var router: Router { viewModel.router }

    private var sheetShowing: Bool {
        switch router.current {
        case .buildingSheet, .settings, .drawer, .dailySummary: return true
        default: return false
        }
    }

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { sheetShowing },
            set: { if !$0, sheetShowing { router.dismiss() } }
        )) {
            Group {
                switch router.current {
                case .buildingSheet(let id, let part):
                    BuildingSheetView(viewModel: viewModel, id: id, part: part)
                case .settings:
                    SettingsView(viewModel: viewModel)
                case .dailySummary:
                    DailySummaryView(viewModel: viewModel)
                case .drawer(.notificationAsk):
                    NotificationAskView(viewModel: viewModel)
                default:
                    EmptyView()
                }
            }
            .kuiSheet()
        }
    }
}

extension View {
    /// The system sheet, drawn on Kenney parchment with the Kenney font.
    func kuiSheet() -> some View {
        self.kuiText()
            .presentationBackground { KPanel(style: .parchment).ignoresSafeArea() }
            .presentationCornerRadius(18)
            .presentationDragIndicator(.hidden)
    }
}

struct RouteOverlays: View {
    let viewModel: CityViewModel
    let targets: [String: Anchor<CGRect>]

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // First run: the intro covers everything (R16.1).
                if case .intro(let text, let button) = viewModel.firstRunPhase {
                    IntroView(text: text, button: button) { Task { await viewModel.continueFromIntro() } }
                }
                switch viewModel.router.current {
                case .resourcePopover(let type):
                    popover(PopoverAnchor.resource(type), in: proxy) {
                        ResourcePopoverContent(viewModel: viewModel, type: type)
                    }
                case .peoplePopover:
                    popover(PopoverAnchor.people, in: proxy) {
                        PeoplePopoverView(model: viewModel.peoplePopover)
                    }
                case .syncPopover:
                    popover(PopoverAnchor.sync, in: proxy) { SyncPopoverContent(viewModel: viewModel) }
                case .collected(let payload):
                    Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { viewModel.dismissCollected() }
                    CollectedModalView(payload: payload, data: viewModel.data) { viewModel.dismissCollected() }
                case .dialog(let hint):
                    if let anchor = targets[hint.target] {
                        let rect = proxy[anchor].insetBy(dx: -4, dy: -4)
                        PulsingOutline()
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                    }
                    VStack {
                        Spacer()
                        DialogBox(
                            text: hint.text,
                            hint: (gotIt: { viewModel.gotIt(hint) }, tipsOff: { viewModel.turnTipsOff() })
                        )
                        .padding(.bottom, 90).padding(.horizontal, 16)
                    }
                case .blocked:
                    BlockedView()
                default:
                    EmptyView()
                }
            }
            .kuiText()
        }
    }

    @ViewBuilder
    private func popover<C: View>(_ id: String, in proxy: GeometryProxy, @ViewBuilder content: @escaping () -> C) -> some View {
        if let anchor = targets[id] {
            KPopover(anchor: proxy[anchor], container: proxy.size, onDismiss: { viewModel.router.dismiss() }, content: content)
        }
    }
}
