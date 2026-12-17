import SwiftUI

struct SchoolProsConsSection: View {
  let pros: [String]
  let cons: [String]
  @Binding var newPro: String
  @Binding var newCon: String
  let onAddPro: () async -> Void
  let onRemovePro: (Int) async -> Void
  let onAddCon: () async -> Void
  let onRemoveCon: (Int) async -> Void
  let isAddingPro: Bool
  let isAddingCon: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Pros & Cons")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)

      HStack(alignment: .top, spacing: 16) {
        // Pros column
        VStack(alignment: .leading, spacing: 8) {
          Text("Pros")
            .font(.brand(.subheadline))
            .fontWeight(.semibold)
            .foregroundStyle(Color.successGreen)

          ForEach(Array(pros.enumerated()), id: \.element) { index, pro in
            ProItem(text: pro) {
              Task { await onRemovePro(index) }
            }
          }

          HStack(spacing: 8) {
            TextField("Add a pro...", text: $newPro)
              .textFieldStyle(.roundedBorder)
              .onSubmit {
                Task { await onAddPro() }
              }
              .accessibilityIdentifier("pro-text-field")
              .accessibilityLabel(String(localized: "Add pro input"))

            Button {
              Task { await onAddPro() }
            } label: {
              if isAddingPro {
                ProgressView()
                  .progressViewStyle(.circular)
                  .scaleEffect(0.8)
                  .accessibilityLabel(String(localized: "Adding pro"))
              } else {
                Image(systemName: "plus.circle.fill")
                  .foregroundStyle(Color.successGreen)
                  .font(.brand(.title2))
                  .accessibilityHidden(true)
              }
            }
            .accessibilityIdentifier("add-pro-button")
            .frame(minWidth: 44, minHeight: 44)
            .disabled(newPro.trimmingCharacters(in: .whitespaces).isEmpty || isAddingPro)
            .accessibilityLabel(isAddingPro ? String(localized: "Adding pro") : String(localized: "Add pro"))
          }
        }
        .frame(maxWidth: .infinity)

        // Cons column
        VStack(alignment: .leading, spacing: 8) {
          Text("Cons")
            .font(.brand(.subheadline))
            .fontWeight(.semibold)
            .foregroundStyle(Color.errorRed)

          ForEach(Array(cons.enumerated()), id: \.element) { index, con in
            ConItem(text: con) {
              Task { await onRemoveCon(index) }
            }
          }

          HStack(spacing: 8) {
            TextField("Add a con...", text: $newCon)
              .textFieldStyle(.roundedBorder)
              .onSubmit {
                Task { await onAddCon() }
              }
              .accessibilityIdentifier("con-text-field")
              .accessibilityLabel(String(localized: "Add con input"))

            Button {
              Task { await onAddCon() }
            } label: {
              if isAddingCon {
                ProgressView()
                  .progressViewStyle(.circular)
                  .scaleEffect(0.8)
                  .accessibilityLabel(String(localized: "Adding con"))
              } else {
                Image(systemName: "plus.circle.fill")
                  .foregroundStyle(Color.errorRed)
                  .font(.brand(.title2))
                  .accessibilityHidden(true)
              }
            }
            .accessibilityIdentifier("add-con-button")
            .frame(minWidth: 44, minHeight: 44)
            .disabled(newCon.trimmingCharacters(in: .whitespaces).isEmpty || isAddingCon)
            .accessibilityLabel(isAddingCon ? String(localized: "Adding con") : String(localized: "Add con"))
          }
        }
        .frame(maxWidth: .infinity)
      }
    }
    .padding()
    .background(Color(.systemGray6))
    .clipShape(.rect(cornerRadius: 12))
  }
}

#Preview {
  ScrollView {
    SchoolProsConsSection(
      pros: [
        "Excellent academic reputation",
        "Strong baseball program",
        "Beautiful campus"
      ],
      cons: [
        "Far from home",
        "Expensive tuition",
        "Cold weather"
      ],
      newPro: .constant(""),
      newCon: .constant(""),
      onAddPro: {},
      onRemovePro: { _ in },
      onAddCon: {},
      onRemoveCon: { _ in },
      isAddingPro: false,
      isAddingCon: false
    )
    .padding()
  }
}
