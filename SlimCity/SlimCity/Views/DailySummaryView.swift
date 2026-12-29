import SwiftUI
import SlimCityCore

/// The daily summary (feedback 1): each ring, the resource it feeds, today's
/// progress against the daily max, and what was collected. Plain controls.
struct DailySummaryView: View {
    let viewModel: CityViewModel

    var body: some View {
        let summary = viewModel.dailySummary
        VStack(alignment: .leading, spacing: 14) {
            if let away = viewModel.overnightView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(OvernightView.title).font(.title3.bold())
                    ForEach(away.scaffolds, id: \.self) { Text($0) }
                    if let stock = away.stockLine { Text(stock) }
                    ForEach(away.days, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
                }
                Divider()
            }
            Text("Daily summary").font(.title2.bold())
            ForEach(summary.rows) { row in
                HStack(alignment: .top, spacing: 10) {
                    ResourceIcon(type: row.resource, data: viewModel.data)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(row.ring) feeds \(row.resourceName)").bold()
                        Text(row.maxPercent > 0
                             ? "\(row.ringPercent)% of \(row.maxPercent)% daily max"
                             : "\(row.ringPercent)% of the goal, no daily max")
                        Text(row.maxReached
                             ? "Daily max reached. \(row.collectedToday) collected today."
                             : "\(row.collectedToday) collected today")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Button("Close") { viewModel.router.dismiss() }.buttonStyle(.bordered)
        }
        .onDisappear { viewModel.dismissOvernight() }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.medium, .large])
    }
}
