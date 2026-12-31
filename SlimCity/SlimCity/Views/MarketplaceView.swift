import SwiftUI
import SlimCityCore

/// The Marketplace screen: pick a resource, a stepper, the gold cost, Buy, and "Bought today"
/// (town R2.4, R2.7). Kenney skin.
struct MarketplaceView: View {
    let model: MarketplaceModel
    let data: GameData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Swap gold for goods").font(KUI.headline)
            HStack(spacing: 8) {
                ForEach(model.sellable, id: \.self) { type in
                    Button { model.pick(type) } label: {
                        HStack(spacing: 4) {
                            ResourceIcon(type: type, data: data, size: 16)
                            Text(name(type))
                        }
                    }
                    .buttonStyle(KButtonStyle(kind: model.resource == type ? .red : .brown, compact: true))
                    .accessibilityAddTraits(model.resource == type ? .isSelected : [])
                }
            }
            HStack(spacing: 12) {
                Button { model.decrement() } label: { Image(systemName: "minus") }.buttonStyle(.kuiRound)
                    .accessibilityLabel("Buy fewer")
                Text("\(model.count)").font(KUI.headline).frame(minWidth: 40)
                Button { model.increment() } label: { Image(systemName: "plus") }.buttonStyle(.kuiRound)
                    .accessibilityLabel("Buy more")
            }
            HStack(spacing: 6) {
                Text("Cost")
                ResourceIcon(type: .gold, data: data, size: 16)
                Text("\(model.goldCost) gold").font(KUI.subheadline.bold())
            }
            Button("Buy") { model.buy() }.buttonStyle(.kui).disabled(!model.canBuy)
            VStack(alignment: .leading, spacing: 4) {
                Text("Bought today").font(KUI.headline)
                ForEach(model.boughtToday, id: \.resource) { line in
                    HStack(spacing: 6) {
                        ResourceIcon(type: line.resource, data: data, size: 16)
                        Text("\(name(line.resource)): \(line.amount)")
                    }
                }
            }
        }
    }

    private func name(_ type: ResourceType) -> String {
        data.rule(for: type)?.displayName ?? type.rawValue.capitalized
    }
}
