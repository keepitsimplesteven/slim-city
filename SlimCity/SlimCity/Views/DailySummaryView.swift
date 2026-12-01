import SwiftUI
import SlimCityCore

/// The daily summary (feedback 1): each ring, the resource it feeds, today's
/// progress against the daily max, and what was collected. Plain controls.
struct DailySummaryView: View {
    let viewModel: CityViewModel

    var body: some View {
        let summary = viewModel.dailySummary
        VStack(alignment: .leading, spacing: 14) {
            Text("Daily summary").font(.title2.bold())
            ForEach(summary.rows) { row in
                HStack(alignment: .top, spacing: 10) {
                    ResourceIcon(type: row.resource, data: viewModel.data)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(row.ring) feeds \(row.resourceName)").bold()
                        Text("\(row.ringPercent)% of \(row.maxPercent)% daily max")
                        Text(row.maxReached
                             ? "Daily max reached. \(row.collectedToday) collected today."
                             : "\(row.collectedToday) collected today")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Button("Close") { viewModel.router.dismiss() }.buttonStyle(.bordered)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.medium])
    }
}
