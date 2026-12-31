import SwiftUI
import SlimCityCore

/// The Mission board screen, variant A of the prototype: three stacked cards, easy to hard (town R3.15).
/// No "Collect all". Kenney skin.
struct MissionBoardView: View {
    let model: MissionBoardModel
    let data: GameData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let empty = model.emptyText {
                Text(empty).foregroundStyle(KUI.inkSoft)
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mission board").font(KUI.headline)
                        Text("New missions at midnight").font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                    }
                    Spacer()
                    Text(model.hoursLeftText).font(KUI.footnote).kuiPanel(.dark, padding: 8)
                }
                ForEach(model.cards) { card in cardView(card) }
                if let line = model.allDoneLine { Text(line).font(KUI.subheadline).frame(maxWidth: .infinity) }
                if let note = model.reflectionNoteText { Text(note).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
                if let line = model.multipliersLine { Text(line).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
                if let line = model.readFailedLine { Text(line).font(KUI.footnote).foregroundStyle(KUI.danger) }
            }
        }
        .task { await model.refresh() }
    }

    private func cardView(_ card: MissionCard) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: Self.symbol(card.id)).font(.system(size: 26)).frame(width: 34)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(card.name).font(KUI.headline)
                    Text(card.tierTag).font(KUI.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(KUI.ink.opacity(0.15)))
                }
                Text(card.blurb).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                KProgressBar(progress: card.fraction, color: BuildingSheetView.barColor(card.resource))
                Text(card.progressText).font(KUI.footnote).foregroundStyle(KUI.inkSoft)
            }
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    ResourceIcon(type: card.resource, data: data, size: 16)
                    Text("\(card.reward)").font(KUI.subheadline.bold())
                }
                button(card)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(KUI.ink.opacity(0.07)))
        .overlay {
            if card.state == .done { RoundedRectangle(cornerRadius: 12).stroke(KUI.ink, lineWidth: 2) }
        }
        .opacity(card.state == .collected ? 0.5 : 1)
    }

    @ViewBuilder
    private func button(_ card: MissionCard) -> some View {
        switch card.state {
        case .active:
            Button("Collect") {}.buttonStyle(KButtonStyle(kind: .grey, compact: true)).disabled(true)
        case .done:
            Button("Collect") { model.collect(card.id) }.buttonStyle(KButtonStyle(compact: true))
        case .collected:
            Text("Collected").font(KUI.footnote.bold())
        }
    }

    private static func symbol(_ kind: String) -> String {
        switch kind {
        case "patrol": return "figure.walk"
        case "courier": return "figure.run"
        case "repairs": return "hammer.fill"
        default: return "leaf.fill"
        }
    }
}
