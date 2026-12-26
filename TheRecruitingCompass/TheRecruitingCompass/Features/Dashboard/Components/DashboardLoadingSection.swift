import SwiftUI

struct DashboardLoadingSection: View {
  var body: some View {
    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
      ForEach(0..<6, id: \.self) { _ in
        StatCard(
          title: String(localized: "Loading"),
          count: 0,
          icon: "circle",
          metric: .schools,
          isEnabled: false,
          destination: nil
        )
        .redacted(reason: .placeholder)
      }
    }
  }
}
