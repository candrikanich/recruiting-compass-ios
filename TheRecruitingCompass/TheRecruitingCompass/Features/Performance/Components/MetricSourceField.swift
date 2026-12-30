import SwiftUI

struct MetricSourceField: View {
  @Binding var source: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Source")
        .font(.brand(.subheadline))
        .fontWeight(.medium)
        .accessibilityHidden(true)
      HStack(spacing: 8) {
        TextField("e.g., Team stats", text: $source)
          .textFieldStyle(.roundedBorder)
          .textInputAutocapitalization(.sentences)
          .accessibilityLabel(String(localized: "Source"))
          .accessibilityHint(hint)
        Menu {
          ForEach(MetricSource.suggestions, id: \.self) { suggestion in
            Button(suggestion) { source = suggestion }
          }
        } label: {
          Image(systemName: "chevron.down.circle")
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Choose a source"))
      }
      Text(hint)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
  }

  private var hint: String {
    String(localized: "Where the number came from. It goes next to the date when you message a coach.")
  }
}
