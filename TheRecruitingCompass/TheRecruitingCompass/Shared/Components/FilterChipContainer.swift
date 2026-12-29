import SwiftUI

struct FilterChipContainer<Content: View>: View {
  enum Style {
    case outlined
    case filled
  }

  let hasFilters: Bool
  let style: Style
  let onClearAll: () -> Void
  @ViewBuilder let chips: () -> Content

  init(
    hasFilters: Bool,
    style: Style = .outlined,
    onClearAll: @escaping () -> Void,
    @ViewBuilder chips: @escaping () -> Content
  ) {
    self.hasFilters = hasFilters
    self.style = style
    self.onClearAll = onClearAll
    self.chips = chips
  }

  var body: some View {
    if hasFilters {
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          chips()

          clearAllButton
        }
        .padding(.horizontal, 16)
      }
      .scrollIndicators(.hidden)
    }
  }

  @ViewBuilder
  private var clearAllButton: some View {
    Button("Clear all") {
      onClearAll()
    }
    .buttonStyle(.tapTarget)
    .font(.brand(.subheadline))
    .fontWeight(style == .filled ? .medium : .regular)
    .foregroundStyle(clearAllColor)
    .accessibilityLabel(String(localized: "Clear all filters"))
    .accessibilityHint("Removes all active filters")
  }

  private var clearAllColor: Color {
    switch style {
    case .outlined:
      return Color.accentPrimary
    case .filled:
      return .white
    }
  }
}

#Preview("Outlined Style") {
  FilterChipContainer(
    hasFilters: true,
    style: .outlined,
    onClearAll: {}
  ) {
    FilterChip(label: "Role: head coach", style: .outlined) {}
    FilterChip(label: "Last 30 days", style: .outlined) {}
  }
}

#Preview("Filled Style") {
  FilterChipContainer(
    hasFilters: true,
    style: .filled,
    onClearAll: {}
  ) {
    FilterChip(label: "Division: D1", style: .filled) {}
    FilterChip(label: "Status: interested", style: .filled) {}
  }
}

#Preview("No Filters") {
  FilterChipContainer(
    hasFilters: false,
    style: .outlined,
    onClearAll: {}
  ) {
    FilterChip(label: "Should not show", style: .outlined) {}
  }
}
