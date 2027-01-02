import SwiftUI
import SlimCityCore

/// The Dock screen (town R9), from the prototype `08-dock-v2.html`: the city list, the
/// three-row offer form, the waiting and counter screens, and the contract. Kenney skin.
///
/// A one second timer runs while the screen is open and calls `DockModel.tick`, so the five
/// second reply from a city shows without waiting for a sync.
struct DockView: View {
    let model: DockModel
    let data: GameData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.subtitle).font(KUI.headline)
            }
            switch model.screen {
            case .list: list
            case .offerForm: offerForm(send: "Send offer")
            case .waiting(let id): waiting(id)
            case .incoming(let id): incoming(id)
            case .counterForm(let id): counterForm(id)
            case .contract: contract
            }
            if let error = model.lastError { Text(Self.message(error)).font(KUI.footnote).foregroundStyle(KUI.danger) }
            logSection
        }
        .task {
            while !Task.isCancelled {
                model.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: List (R9.1)

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.openCountText).font(KUI.subheadline.bold())
            ForEach(model.negotiations) { row in negotiationRow(row) }
            ForEach(model.cities) { city in
                Button { model.selectCity(city.id) } label: { cityRow(city) }
                    .buttonStyle(.plain)
                    .disabled(model.slotsFull)
                    .opacity(model.slotsFull ? 0.5 : 1)
            }
            if model.slotsFull { Text(Self.message(.slotsFull)).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
        }
    }

    private func cityRow(_ city: DockCityRow) -> some View {
        HStack(spacing: 10) {
            Image(systemName: Self.symbol(city.icon)).font(.system(size: 24)).frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(city.name).font(KUI.headline)
                    Text(city.tag).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                }
                HStack(spacing: 10) {
                    ForEach(city.strengths, id: \.resource) { s in
                        HStack(spacing: 3) {
                            ResourceIcon(type: s.resource, data: data, size: 14)
                            KProgressBar(progress: s.fraction, color: BuildingSheetView.barColor(s.resource))
                                .frame(width: 44)
                        }
                    }
                }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(KUI.inkSoft)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(KUI.ink.opacity(0.07)))
        .contentShape(Rectangle())
    }

    private func negotiationRow(_ row: DockNegotiationRow) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(row.waitingOnMe ? "\(row.cityName) sent an offer" : "Waiting for \(row.cityName)").font(KUI.headline)
                Spacer()
                if let timer = row.timerText { Text(timer).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
            }
            ForEach(row.lines, id: \.self) { Text($0).font(KUI.subheadline) }
            HStack(spacing: 8) {
                if row.waitingOnMe {
                    Button("Accept") { model.accept(row.id) }.buttonStyle(KButtonStyle(compact: true))
                    Button("Counter") { model.beginCounter(row.id) }.buttonStyle(KButtonStyle(compact: true))
                    Button("Decline") { model.decline(row.id) }.buttonStyle(KButtonStyle(kind: .red, compact: true))
                } else {
                    Button("Open") { model.openNegotiation(row.id) }.buttonStyle(KButtonStyle(compact: true))
                    Button("Cancel offer") { model.cancelNegotiation(row.id) }.buttonStyle(KButtonStyle(kind: .red, compact: true))
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(KUI.ink.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(KUI.ink, lineWidth: row.waitingOnMe ? 2 : 0))
    }

    // MARK: Offer form (R9.2)

    private func offerForm(send: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            formRow("I need") {
                Menu {
                    ForEach(model.tradable, id: \.self) { r in Button(name(r)) { model.setNeed(r) } }
                } label: { menuLabel(name(model.need)) }
            }
            formRow("I offer") {
                Menu {
                    ForEach(model.tradable, id: \.self) { r in Button(name(r)) { model.setOffer(r) } }
                } label: { menuLabel(name(model.offer)) }
            }
            formRow("For") {
                Menu {
                    ForEach(model.termChoices, id: \.index) { c in Button(c.text) { model.setTerm(c.index) } }
                } label: { menuLabel(model.termChoices.first { $0.index == model.termIndex }?.text ?? "") }
            }
            Text(DockModel.formHint).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
            Button(send) { model.send() }.buttonStyle(.kui).disabled(!model.canSend)
            Button("Back to cities") { model.back() }.buttonStyle(.kuiCompact)
        }
    }

    private func formRow<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            Text(title).font(KUI.subheadline.bold()).frame(width: 70, alignment: .leading)
            content()
            Spacer()
        }
    }

    private func menuLabel(_ text: String) -> some View {
        HStack(spacing: 4) { Text(text); Image(systemName: "chevron.up.chevron.down").font(.system(size: 11)) }
            .font(KUI.subheadline.bold()).foregroundStyle(KUI.ink)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(KUI.ink.opacity(0.12)))
    }

    // MARK: Waiting and counter (R9.3, R9.4)

    private func threadView(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.thread(id)) { m in
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.author).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                    ForEach(m.lines, id: \.self) { Text($0).font(KUI.subheadline) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(KUI.ink.opacity(0.07)))
            }
        }
    }

    private func waiting(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            threadView(id)
            Button("Cancel offer") { model.cancelNegotiation(id) }.buttonStyle(.kuiRed)
            Button("Back to cities") { model.back() }.buttonStyle(.kuiCompact)
        }
    }

    private func incoming(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            threadView(id)
            Button("Accept and sign") { model.accept(id) }.buttonStyle(.kui)
            Button("Counter back") { model.beginCounter(id) }.buttonStyle(.kui)
            Button("Decline") { model.decline(id) }.buttonStyle(.kui)
            Button("Cancel negotiation") { model.cancelNegotiation(id) }.buttonStyle(.kuiRed)
            Button("Back to cities") { model.back() }.buttonStyle(.kuiCompact)
        }
    }

    private func counterForm(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            threadView(id)
            Text("Your counter").font(KUI.headline)
            offerForm(send: "Send counter-offer")
        }
    }

    // MARK: Contract (R9.5)

    @ViewBuilder
    private var contract: some View {
        if let c = model.contractCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("You")
                    Image(systemName: "arrow.right")
                    ResourceIcon(type: c.offer, data: data, size: 18)
                    Spacer()
                    ResourceIcon(type: c.need, data: data, size: 18)
                    Image(systemName: "arrow.left")
                    Text(c.cityName)
                }
                .font(KUI.subheadline.bold())
                HStack {
                    Text(c.termText).font(KUI.subheadline)
                    Spacer()
                    Text(c.timeLeftText).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                }
                KProgressBar(progress: c.fraction)
                Text(c.sentText)
                Text(c.receiveText)
                Text("You get the lump when the term ends.").font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                if let waiting = c.waitingText { Text(waiting).font(KUI.subheadline.bold()) }
                if model.confirmingCancel {
                    Text(DockModel.cancelWarning).font(KUI.footnote).foregroundStyle(KUI.danger)
                    HStack(spacing: 8) {
                        Button("Yes, cancel") { model.cancelContractTapped() }.buttonStyle(KButtonStyle(kind: .red, compact: true))
                        Button("Keep it") { model.keepContract() }.buttonStyle(.kuiCompact)
                    }
                } else {
                    Button("Cancel contract") { model.cancelContractTapped() }.buttonStyle(.kuiCompact)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(KUI.ink.opacity(0.07)))
        }
    }

    // MARK: Log (R7.14)

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Log").font(KUI.headline)
            if model.logLines.isEmpty {
                Text(DockModel.noLogText).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
            } else {
                ForEach(model.logLines, id: \.self) { Text($0).font(KUI.footnote) }
            }
        }
    }

    // MARK: Text

    private func name(_ type: ResourceType) -> String {
        data.rule(for: type)?.displayName ?? type.rawValue.capitalized
    }

    /// The data holds icon names only (art is the owner's call), so these are SF Symbols for now.
    private static func symbol(_ icon: String) -> String {
        switch icon {
        case "sunflower": return "sun.max.fill"
        case "pick": return "hammer.fill"
        case "pine": return "tree.fill"
        case "crown": return "star.fill"
        default: return "building.2.fill"
        }
    }

    private static func message(_ error: DockError) -> String {
        switch error {
        case .contractRunning: return "A contract is already running."
        case .slotsFull: return "Three negotiations are open. Close one to send or receive another."
        case .unknownCity, .unknownNegotiation: return "That is no longer there."
        case .notTradable: return "Gold cannot be traded."
        case .unknownTerm: return "Pick 24, 48 or 72 hours."
        case .notYourTurn: return "Wait for the city to answer."
        }
    }
}
