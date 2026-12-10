import SwiftUI
import SlimCityCore

/// Header slots (R18, R24.3): four resources, people used/total, the sync-age
/// icon and the gear. Each number opens its popover right under it. The cap
/// color comes from data. Plain controls only.
struct HeaderView: View {
    let viewModel: CityViewModel

    private var router: Router { viewModel.router }

    var body: some View {
        let model = viewModel.header
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(ResourceType.allCases, id: \.self) { type in
                    resourceButton(type, model: model)
                }
            }
            .hintTarget("header.resources")
            Spacer(minLength: 0)
            peopleButton(model)
            syncButton
            Button { viewModel.openSettings() } label: { Image(systemName: "gearshape") }
                .accessibilityLabel("Settings")
        }
        .font(.footnote.monospacedDigit())
        .lineLimit(1)                       // a number never wraps to a second line
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .task(id: model.floatingGains) {
            // The minimal payout form: show "+N" for a moment, then clear it.
            guard !model.floatingGains.isEmpty else { return }
            try? await Task.sleep(for: .seconds(3))
            viewModel.clearFloating()
        }
    }

    // MARK: Resources

    private func resourceButton(_ type: ResourceType, model: HeaderModel) -> some View {
        let red = type == .food && model.foodIsRed
        let atMax = model.capReached.contains(type)
        let color: Color = red ? .red : (atMax ? HudColor.named(viewModel.capColorName) : .primary)
        let plus = model.floatingGains.display(type)
        return Button { router.present(.resourcePopover(type)) } label: {
            HStack(spacing: 2) {
                Label("\(model.wallet[type] ?? 0)", systemImage: Self.icon(type))
                if plus > 0 { Text("+\(plus)").font(.caption) }
            }
            .foregroundStyle(color)
        }
        .buttonStyle(.plain)
        .modifier(OptionalHintTarget(id: type == .food ? "header.food" : nil))
        .popover(isPresented: binding(.resourcePopover(type))) {
            Text(viewModel.resourcePopover(type).text)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
    }

    // MARK: People

    private func peopleButton(_ model: HeaderModel) -> some View {
        Button { router.present(.peoplePopover) } label: {
            Label("\(model.peopleUsed)/\(model.peopleTotal)", systemImage: "person.fill")
        }
        .buttonStyle(.plain)
        .popover(isPresented: binding(.peoplePopover)) {
            PeoplePopoverView(model: viewModel.peoplePopover)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
    }

    // MARK: Sync age

    private var syncButton: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Button { router.present(.syncPopover) } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .opacity(viewModel.syncAgeOpacity(now: context.date))
            }
            .buttonStyle(.plain)
            .popover(isPresented: binding(.syncPopover)) {
                Text(viewModel.syncAgeText(now: context.date))
                    .padding()
                    .presentationCompactAdaptation(.popover)
            }
        }
    }

    // MARK: helpers

    private func binding(_ route: Route) -> Binding<Bool> {
        Binding(
            get: { router.current == route },
            set: { if !$0, router.current == route { router.dismiss() } })
    }

    static func icon(_ type: ResourceType) -> String {
        switch type {
        case .food: return "leaf.fill"
        case .wood: return "tree.fill"
        case .stone: return "mountain.2.fill"
        case .gold: return "dollarsign.circle.fill"
        }
    }
}

private struct OptionalHintTarget: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id { content.hintTarget(id) } else { content }
    }
}

struct PeoplePopoverView: View {
    let model: PeoplePopoverModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Food per \(model.intervalMinutes) min: \(format(model.foodPerInterval))")
            Text("Free: \(model.freePeople) people, \(format(model.freeFood)) food")
            Text("Working: \(model.workingPeople) people, \(format(model.workingFood)) food")
            if model.showBuildHouseHint { Text(PeoplePopoverModel.buildHouseText).font(.footnote) }
        }
    }

    private func format(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).doubleValue.formatted(.number.precision(.fractionLength(0...1)))
    }
}

/// Data color names for the cap color (R18.3). An unknown name falls back to yellow.
enum HudColor {
    static func named(_ name: String) -> Color {
        switch name.lowercased() {
        case "gold", "yellow": return .yellow
        case "green": return .green
        case "orange": return .orange
        case "blue": return .blue
        case "red": return .red
        case "purple": return .purple
        default: return .yellow
        }
    }
}
