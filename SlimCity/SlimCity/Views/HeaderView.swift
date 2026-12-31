import SwiftUI
import SlimCityCore

/// Header slots (R18, R24.3): four resources, people used/total and one menu
/// button (sync age and Settings), on a dark Kenney panel. Each item opens its
/// popover right under it (drawn by `RouteOverlays` as a `KPopover`). On a narrow
/// screen the header takes two rows instead of cutting numbers off. The cap
/// color comes from data.
struct HeaderView: View {
    let viewModel: CityViewModel

    private var router: Router { viewModel.router }

    var body: some View {
        let model = viewModel.header
        ViewThatFits(in: .horizontal) {
            // One row when it all fits at full size.
            HStack(spacing: 8) {
                resources(model)
                Spacer(minLength: 4)
                peopleButton(model)
                menuButton
            }
            // Two rows on small phones: resources on top, people and the menu below.
            VStack(alignment: .leading, spacing: 6) {
                resources(model)
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    peopleButton(model)
                    menuButton
                }
            }
        }
        .font(KUI.font(15, bold: true, relativeTo: .footnote).monospacedDigit())
        .lineLimit(1)
        .kuiPanel(.dark, padding: 12)
        .task(id: model.floatingGains) {
            // The minimal payout form: show "+N" for a moment, then clear it.
            guard !model.floatingGains.isEmpty else { return }
            try? await Task.sleep(for: .seconds(3))
            viewModel.clearFloating()
        }
    }

    private func resources(_ model: HeaderModel) -> some View {
        HStack(spacing: 8) {
            ForEach(ResourceType.allCases, id: \.self) { type in
                resourceButton(type, model: model)
            }
        }
        .fixedSize()
        .hintTarget("header.resources")
    }

    // MARK: Resources

    private func resourceButton(_ type: ResourceType, model: HeaderModel) -> some View {
        let red = type == .food && model.foodIsRed
        let atMax = model.capReached.contains(type)
        let color: Color = red ? Color(red: 1, green: 0.45, blue: 0.4) : (atMax ? HudColor.named(viewModel.capColorName) : KUI.cream)
        let plus = model.floatingGains.display(type)
        return Button { router.present(.resourcePopover(type)) } label: {
            HStack(spacing: 3) {
                ZStack {
                    if let ring = viewModel.resourceRing(type) {
                        // A black disc behind the ring, as on the watch, so Apple's ring colors keep their contrast.
                        Circle().fill(Color.black.opacity(0.85)).padding(2)
                        ResourceRingView(model: ring, color: ResourceRingView.defaultColor(type))
                            .padding(3)
                        KRingFrame()
                    }
                    ResourceIcon(type: type, data: viewModel.data, size: 13)
                        .foregroundStyle(viewModel.resourceRing(type) == nil ? color : .white)
                }
                .frame(width: 30, height: 30)
                Text(HeaderNumber.short(model.wallet[type] ?? 0))
                if plus > 0 { Text("+\(plus)").font(KUI.caption) }
            }
            .foregroundStyle(color)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(viewModel.resourcePopover(type).name)
        .accessibilityValue("\(model.wallet[type] ?? 0)")
        .modifier(OptionalHintTarget(id: type == .food ? "header.food" : nil))
        .hintTarget(PopoverAnchor.resource(type))
    }

    // MARK: People

    private func peopleButton(_ model: HeaderModel) -> some View {
        Button { router.present(.peoplePopover) } label: {
            Label("\(model.peopleUsed)/\(model.peopleTotal)", systemImage: "person.fill")
        }
        .buttonStyle(.plain)
        .fixedSize()
        .hintTarget(PopoverAnchor.people)
    }

    // MARK: Menu (sync age and Settings)

    /// One button for the sync age and Settings, to save room. Tap = a popover with
    /// how long ago the last sync was and a Settings button. It does not sync: the
    /// app reads Health on its own. Old data fades the icon, as the sync icon did.
    private var menuButton: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Button { router.present(.syncPopover) } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .bold))
                    .overlay(alignment: .topTrailing) {
                        if viewModel.syncAgeOpacity(now: context.date) < 1 {
                            Circle().fill(Color(red: 1, green: 0.45, blue: 0.4)).frame(width: 7, height: 7).offset(x: 4, y: -3)
                        }
                    }
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu: last synced and settings")
        }
        .fixedSize()
        .hintTarget(PopoverAnchor.sync)
    }
}

/// Header numbers stay short: 999, then 1.2k, 12k, 120k.
enum HeaderNumber {
    static func short(_ n: Int) -> String {
        if abs(n) < 1000 { return "\(n)" }
        let k = Double(n) / 1000
        return abs(k) < 10 ? String(format: "%.1fk", k) : "\(Int(k.rounded(.down)))k"
    }
}

/// Anchor ids for the header popovers, read by `RouteOverlays`.
enum PopoverAnchor {
    static func resource(_ type: ResourceType) -> String { "popover.resource.\(type.rawValue)" }
    static let people = "popover.people"
    static let sync = "popover.sync"
}

/// What the header popovers say. Drawn inside a `KPopover`.
struct ResourcePopoverContent: View {
    let viewModel: CityViewModel
    let type: ResourceType

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ResourceIcon(type: type, data: viewModel.data)
            Text(viewModel.resourcePopover(type).text)
        }
    }
}

struct SyncPopoverContent: View {
    let viewModel: CityViewModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 10) {
                Label(viewModel.syncAgeText(now: context.date), systemImage: "arrow.triangle.2.circlepath")
                if let note = viewModel.syncNote { Text(note).font(KUI.footnote) }
                Button { viewModel.openSettings() } label: { Label("Settings", systemImage: "gearshape.fill") }
                    .buttonStyle(.kuiCompact)
            }
        }
    }
}

/// A ring around a resource icon, mirroring today's watch ring (R11). Lap 1 is
/// the outer ring, lap 2 an inner ring; a full second lap is the daily max. Old
/// numbers draw faint. Slot only: colors default to the watch's red, green and
/// blue; thickness and style are decided in prototype rounds.
struct ResourceRingView: View {
    let model: ResourceRingModel
    let color: Color

    var body: some View {
        ZStack {
            lap(model.lap1, inset: 0)
            if model.lap2 > 0 { lap(model.lap2, inset: 4) }
        }
        .opacity(model.stale ? 0.4 : 1)
        .accessibilityLabel(model.dailyMax ? "Daily max" : "\(Int(model.lap1 * 100))% of ring")
    }

    private func lap(_ progress: Double, inset: CGFloat) -> some View {
        ZStack {
            Circle().inset(by: inset).stroke(color.opacity(0.3), lineWidth: 3)
            Circle().inset(by: inset).trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    /// Food = move, wood = exercise, stone = stand: Apple's Activity ring colors
    /// (Move FA114F, Exercise 92E82A, Stand 1EEAEF). They are made for a black
    /// background, so the header draws a black disc behind each ring.
    static func defaultColor(_ type: ResourceType) -> Color {
        switch type {
        case .food: return Color(red: 0xFA / 255, green: 0x11 / 255, blue: 0x4F / 255)
        case .wood: return Color(red: 0x92 / 255, green: 0xE8 / 255, blue: 0x2A / 255)
        case .stone: return Color(red: 0x1E / 255, green: 0xEA / 255, blue: 0xEF / 255)
        case .gold: return .yellow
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
            if model.showBuildHouseHint { Text(PeoplePopoverModel.buildHouseText).font(KUI.footnote) }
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
