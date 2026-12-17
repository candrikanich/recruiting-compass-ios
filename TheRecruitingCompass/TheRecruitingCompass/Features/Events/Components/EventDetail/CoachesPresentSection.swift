import Foundation
import SwiftUI

struct CoachesPresentSection: View {
  let schoolId: String?
  var schoolName: String?
  let coachesAtEvent: [Coach]
  let availableCoaches: [Coach]
  @Binding var selectedCoachId: String?
  let onRemoveCoach: (String) async -> Void
  let onAddCoach: () async -> Void

  private var isEventLinkedToSchool: Bool {
    guard let id = schoolId, !id.isEmpty else { return false }
    return true
  }

  private var emptyStateText: String? {
    if !isEventLinkedToSchool {
      return String(localized: "Event not linked to school")
    }
    if coachesAtEvent.isEmpty && availableCoaches.isEmpty {
      return String(localized: "No coaches recorded")
    }
    return nil
  }

  private var canAddCoach: Bool {
    isEventLinkedToSchool && !availableCoaches.isEmpty
  }

  var body: some View {
    Section {
      if !isEventLinkedToSchool {
        Text("Event not linked to school")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityLabel(String(localized: "Event not linked to school"))
      } else {
        if let emptyText = emptyStateText {
          Text(emptyText)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(emptyText)
        }

        ForEach(coachesAtEvent) { coach in
          HStack {
            EventCoachCard(coach: coach, schoolName: schoolName)
            Spacer()
            Button(role: .destructive) {
              Task { await onRemoveCoach(coach.id) }
            } label: {
              Image(systemName: "minus.circle.fill")
                .foregroundStyle(Color.errorRed)
            }
            .buttonStyle(.plain)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel(String(localized: "Remove \(coach.fullName)"))
          }
        }

        if canAddCoach {
          Picker("Add Coach", selection: Binding(
            get: { selectedCoachId ?? "" },
            set: { selectedCoachId = $0.isEmpty ? nil : $0 }
          )) {
            Text("Select a coach...").tag("")
            ForEach(availableCoaches) { coach in
              Text(coach.fullName).tag(coach.id)
            }
          }
          .accessibilityLabel(String(localized: "Add coach to event"))
          .onChange(of: selectedCoachId) { _, newValue in
            if newValue != nil {
              Task { await onAddCoach() }
            }
          }
        }
      }
    } header: {
      HStack {
        Text("Coaches Present")
        Spacer()
        Text("\(coachesAtEvent.count)")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
  }
}
