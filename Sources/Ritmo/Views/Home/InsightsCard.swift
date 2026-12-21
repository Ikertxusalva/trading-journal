import SwiftUI

/// «Lo que te funciona»: las relaciones más claras entre tus datos.
struct InsightsCard: View {
    @EnvironmentObject var store: AppStore
    var limit = 3
    var showHeader = true

    var body: some View {
        let items = Array(store.insights().prefix(limit))
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                if showHeader {
                    VStack(alignment: .leading, spacing: 2) {
                        MonoLabel(text: "Relaciones · últimos 30 días")
                        Text("Lo que te funciona")
                            .font(Theme.Font.section)
                            .foregroundStyle(Theme.textPrimary)
                    }
                }
                ForEach(items) { InsightRow(insight: $0) }
            }
            .card()
            .accessibilityIdentifier("home.insights")
        }
    }
}

struct InsightRow: View {
    let insight: Insight

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(systemName: insight.icon, tint: insight.positive ? Theme.positive : Theme.warning, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(insight.text)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(insight.detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
