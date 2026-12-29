import SwiftUI

struct OfferEditForm: View {
  @Binding var editData: OfferEditData
  let isUpdating: Bool
  let onSave: () async -> Void
  let onCancel: () -> Void
  @FocusState private var focusedField: String?
  private let fieldOrder = ["amount", "percentage", "conditions", "notes"]

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text("Edit offer")
        .font(.brand(.headline))

      offerTypePicker
      statusPicker
      amountField
      percentageField
      offerDatePicker
      deadlineDatePicker
      conditionsField
      notesField

      actionButtons
    }
    .padding()
    .background(Color(.secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .padding(.horizontal)
    .keyboardFieldNavigation(focusedField: $focusedField, order: fieldOrder)
  }

  // MARK: - Form Fields

  @ViewBuilder
  private var offerTypePicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Offer type")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      Picker("Offer type", selection: $editData.offerType) {
        ForEach(OfferType.selectableCases, id: \.self) { type in
          Text(type.displayName).tag(type)
        }
      }
      .pickerStyle(.menu)
      .accessibilityLabel(String(localized: "Offer type"))
    }
  }

  @ViewBuilder
  private var statusPicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Status")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      Picker("Status", selection: $editData.status) {
        ForEach(OfferStatus.selectableCases, id: \.self) { status in
          Text(status.displayName).tag(status)
        }
      }
      .pickerStyle(.menu)
      .accessibilityLabel(String(localized: "Offer status"))
    }
  }

  @ViewBuilder
  private var amountField: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Scholarship amount ($)")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      TextField(
        "Amount",
        value: $editData.scholarshipAmount,
        format: .number
      )
      .keyboardType(.numberPad)
      .textFieldStyle(.roundedBorder)
      .focused($focusedField, equals: "amount")
      .accessibilityLabel(String(localized: "Scholarship amount in dollars"))
    }
  }

  @ViewBuilder
  private var percentageField: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Scholarship percentage (%)")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      TextField(
        "Percentage",
        value: $editData.scholarshipPercentage,
        format: .number
      )
      .keyboardType(.numberPad)
      .textFieldStyle(.roundedBorder)
      .focused($focusedField, equals: "percentage")
      .accessibilityLabel(String(localized: "Scholarship percentage, enter 0 to 100"))
    }
  }

  @ViewBuilder
  private var offerDatePicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Offer date")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      DatePicker(
        "Offer date",
        selection: $editData.offerDate,
        displayedComponents: .date
      )
      .labelsHidden()
      .accessibilityLabel(String(localized: "Offer date"))
    }
  }

  @ViewBuilder
  private var deadlineDatePicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Deadline date")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      HStack {
        if let deadline = editData.deadlineDate {
          DatePicker(
            "Deadline",
            selection: Binding(
              get: { deadline },
              set: { editData.deadlineDate = $0 }
            ),
            displayedComponents: .date
          )
          .labelsHidden()

          Button("Clear") {
            editData.deadlineDate = nil
          }
          .buttonStyle(.tapTarget)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
        } else {
          Button("Set deadline") {
            editData.deadlineDate = .now
          }
          .buttonStyle(.tapTarget)
          .font(.brand(.subheadline))
        }
      }
      .accessibilityLabel(String(localized: "Deadline date"))
    }
  }

  @ViewBuilder
  private var conditionsField: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Conditions")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      TextField("Conditions or requirements...", text: $editData.conditions, axis: .vertical)
        .lineLimit(3...6)
        .textFieldStyle(.roundedBorder)
        .submitLabel(.next)
        .focused($focusedField, equals: "conditions")
        .onSubmit { focusedField = "notes" }
        .accessibilityLabel(String(localized: "Offer conditions"))
    }
  }

  @ViewBuilder
  private var notesField: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Notes")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      TextField("Additional notes...", text: $editData.notes, axis: .vertical)
        .lineLimit(3...6)
        .textFieldStyle(.roundedBorder)
        .submitLabel(.done)
        .focused($focusedField, equals: "notes")
        .onSubmit { focusedField = nil }
        .accessibilityLabel(String(localized: "Offer notes"))
    }
  }

  // MARK: - Actions

  @ViewBuilder
  private var actionButtons: some View {
    HStack(spacing: 12) {
      Button {
        Task { await onSave() }
      } label: {
        if isUpdating {
          ProgressView()
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        } else {
          Text("Save changes")
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
      }
      .buttonStyle(.borderedProminent)
      .disabled(isUpdating)
      .accessibilityIdentifier("offer-save-button")
      .accessibilityLabel(String(localized: "Save Changes"))
      .accessibilityHint("Saves edits to this offer")

      Button {
        onCancel()
      } label: {
        Text("Cancel")
          .fontWeight(.semibold)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 8)
      }
      .buttonStyle(.bordered)
      .disabled(isUpdating)
      .accessibilityIdentifier("offer-cancel-button")
      .accessibilityLabel(String(localized: "Cancel"))
      .accessibilityHint("Discards changes and closes edit mode")
    }
  }
}
