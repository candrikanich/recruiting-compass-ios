import SwiftUI

/// A date of birth that stays unset until someone picks one. A bare `DatePicker` always holds a date, so a form
/// nobody touched would report an age nobody entered. Nothing is written to `date` until "Done".
struct RequiredDateOfBirthField: View {
  @Binding var date: Date?
  let accessibilityLabel: String

  @State private var isPicking = false
  @State private var draft = Date.now

  /// Where the wheels open: a typical high school athlete, so there is less to scroll.
  private static let openingAge = 16

  var body: some View {
    Button {
      draft = date ?? Calendar.current.date(byAdding: .year, value: -Self.openingAge, to: .now) ?? .now
      isPicking = true
    } label: {
      Text(date.map { $0.formatted(date: .long, time: .omitted) } ?? String(localized: "Select date of birth"))
        .font(.brand(.body))
        .foregroundStyle(date == nil ? Color.secondary : Color.primary)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 12)
        .background(Color(uiColor: .secondarySystemBackground))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(uiColor: .separator), lineWidth: 1))
        .clipShape(.rect(cornerRadius: 8))
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityValue(date.map { $0.formatted(date: .long, time: .omitted) } ?? String(localized: "Not set"))
    .accessibilityHint(String(localized: "Opens a date picker"))
    .accessibilityIdentifier("dateOfBirthField")
    .sheet(isPresented: $isPicking) { picker }
  }

  @ViewBuilder
  private var picker: some View {
    NavigationStack {
      DatePicker(accessibilityLabel, selection: $draft, in: ...Date.now, displayedComponents: .date)
        .datePickerStyle(.wheel)
        .labelsHidden()
        .navigationTitle(String(localized: "Date of birth"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(String(localized: "Cancel")) { isPicking = false }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button(String(localized: "Done")) {
              date = draft
              isPicking = false
            }
            .accessibilityIdentifier("dateOfBirthDone")
          }
        }
    }
    .presentationDetents([.medium])
  }
}
