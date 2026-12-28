import SwiftUI

/// "Which film?" on the "Complete your info" step: pick a saved film or paste any link.
/// Mirrors the film row in web `MissingInfoStep.vue`.
struct QuickCommFilmField: View {
  let title: String
  let prompt: String
  let films: [VideoLink]
  @Binding var link: String
  let isRequired: Bool
  let fieldId: String
  let focusedField: FocusState<String?>.Binding

  /// Nil when the link was pasted, so the menu never claims it is a saved film.
  private var savedFilm: Binding<String?> {
    Binding(
      get: { films.first { $0.url == link }?.url },
      set: { link = $0 ?? "" })
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.brand(.subheadline, weight: .medium))
      Text(prompt)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
      if !films.isEmpty {
        Picker(title, selection: savedFilm) {
          Text("Choose a saved film").tag(String?.none)
          ForEach(films) { film in
            Text(Self.label(for: film)).tag(String?.some(film.url))
          }
        }
        .pickerStyle(.menu)
        .frame(minHeight: 44)
        .accessibilityIdentifier("quickCommFilmPicker")
      }
      TextField("https://", text: $link)
        .textFieldStyle(.roundedBorder)
        .keyboardType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .focused(focusedField, equals: fieldId)
        .accessibilityLabel(isRequired
          ? String(localized: "Film link. Required") : String(localized: "Film link"))
        .accessibilityIdentifier("quickCommFilmLink")
    }
  }

  static func label(for film: VideoLink) -> String {
    let name = film.title.nonBlankTrimmed ?? film.url
    return film.healthStatus == .broken ? String(localized: "\(name) (link may be broken)") : name
  }
}
