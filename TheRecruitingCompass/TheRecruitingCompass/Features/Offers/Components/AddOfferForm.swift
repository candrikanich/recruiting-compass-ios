import SwiftUI

struct AddOfferForm: View {
  @Binding var formState: NewOfferFormState
  let schools: [School]
  let isSubmitting: Bool
  let onSave: () -> Void
  let onCancel: () -> Void
  @FocusState private var focusedField: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Log new offer")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)

      SchoolPicker(
        selectedSchoolId: $formState.schoolId,
        schools: schools,
        isDisabled: isSubmitting
      )

      Picker("Offer type", selection: $formState.offerType) {
        ForEach(OfferType.selectableCases, id: \.self) { type in
          Text(type.displayName).tag(type)
        }
      }
      .accessibilityLabel(String(localized: "Offer type"))

      Picker("Status", selection: $formState.status) {
        ForEach(OfferStatus.selectableCases, id: \.self) { status in
          Text(status.displayName).tag(status)
        }
      }
      .accessibilityLabel(String(localized: "Offer status"))

      VStack(alignment: .leading, spacing: 4) {
        Text("Scholarship %")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)

        TextField("e.g. 50", text: $formState.scholarshipPercentageText)
          .keyboardType(.numberPad)
          .textFieldStyle(.roundedBorder)
          .focused($focusedField, equals: "percentage")
          .accessibilityLabel(String(localized: "Scholarship percentage, enter 0 to 100"))
      }

      VStack(alignment: .leading, spacing: 4) {
        Text("Scholarship amount")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)

        TextField("e.g. 50000", text: $formState.scholarshipAmount)
          .keyboardType(.decimalPad)
          .textFieldStyle(.roundedBorder)
          .focused($focusedField, equals: "amount")
          .accessibilityLabel(String(localized: "Scholarship amount in dollars"))
      }

      DatePicker("Offer date", selection: $formState.offerDate, displayedComponents: .date)
        .accessibilityLabel(String(localized: "Offer date"))

      Toggle("Has deadline", isOn: $formState.hasDeadline)
        .accessibilityLabel(String(localized: "Offer has a deadline"))

      if formState.hasDeadline {
        DatePicker("Deadline", selection: $formState.deadlineDate, displayedComponents: .date)
          .accessibilityLabel(String(localized: "Deadline date"))
      }

      VStack(alignment: .leading, spacing: 4) {
        Text("Notes")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)

        TextEditor(text: $formState.notes)
          .frame(minHeight: 60)
          .overlay(
            RoundedRectangle(cornerRadius: 8)
              .stroke(Color(.systemGray4), lineWidth: 1)
          )
          .focused($focusedField, equals: "notes")
          .accessibilityLabel(String(localized: "Offer notes"))
      }

      if !formState.validationErrors.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(formState.validationErrors, id: \.self) { error in
            Text(error)
              .font(.brand(.caption))
              .foregroundStyle(Color.errorRed)
              .accessibilityLabel(String(localized: "Error: \(error)"))
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Form errors: \(formState.validationErrors.joined(separator: ", "))"))
      }

      HStack {
        Button("Cancel") {
          onCancel()
        }
        .frame(minHeight: 44)
        .accessibilityLabel(String(localized: "Cancel adding offer"))

        Spacer()

        Button {
          onSave()
        } label: {
          if isSubmitting {
            ProgressView()
              .frame(minWidth: 44, minHeight: 44)
          } else {
            Text("Save offer")
              .fontWeight(.semibold)
              .frame(minHeight: 44)
          }
        }
        .disabled(!formState.isValid || isSubmitting)
        .accessibilityLabel(String(localized: "Save offer"))
        .accessibilityHint(isSubmitting ? "Saving in progress" : "Double tap to save offer")
      }
    }
    .padding(16)
    .background(Color(.secondarySystemBackground))
    .clipShape(.rect(cornerRadius: 12))
    .keyboardFieldNavigation(focusedField: $focusedField, order: ["percentage", "amount", "notes"])
  }
}
