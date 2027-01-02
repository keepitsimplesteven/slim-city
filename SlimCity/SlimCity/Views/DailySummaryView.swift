import SwiftUI
import SlimCityCore

/// The daily summary (feedback 1): each ring, the resource it feeds, today's
/// progress against the daily max, and what was collected. Kenney skin.
struct DailySummaryView: View {
    let viewModel: CityViewModel

    var body: some View {
        let summary = viewModel.dailySummary
        // Scrolls, so the title and Close button are never cut off at the smaller detent.
        ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            if let away = viewModel.overnightView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(OvernightView.title).font(KUI.headline)
                    ForEach(away.scaffolds, id: \.self) { Text($0) }
                    if let stock = away.stockLine { Text(stock) }
                    ForEach(away.contracts, id: \.self) { Text($0) }
                    ForEach(away.days, id: \.self) { Text($0).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
                }
                Rectangle().fill(KUI.ink.opacity(0.25)).frame(height: 2)
            }
            Text("Daily summary").font(KUI.title)
            ForEach(summary.rows) { row in
                HStack(alignment: .top, spacing: 10) {
                    ResourceIcon(type: row.resource, data: viewModel.data)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(row.ring) feeds \(row.resourceName)").font(KUI.headline)
                        Text(row.maxPercent > 0
                             ? "\(row.ringPercent)% of \(row.maxPercent)% daily max"
                             : "\(row.ringPercent)% of the goal, no daily max")
                        Text(row.maxReached
                             ? "Daily max reached. \(row.collectedToday) collected today."
                             : "\(row.collectedToday) collected today")
                            .font(KUI.footnote).foregroundStyle(KUI.inkSoft)
                    }
                }
            }
            Button("Close") { viewModel.router.dismiss() }.buttonStyle(.kui)
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onDisappear { viewModel.dismissOvernight() }
        .presentationDetents([.fraction(0.8), .large])
    }
}
