import SwiftUI

struct PreferenceRow: View {
  let preference: SchoolPreference
  let onToggleDealbreaker: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: categoryIcon)
        .foregroundStyle(categoryColor)
        .frame(width: 24)

      VStack(alignment: .leading, spacing: 4) {
        Text(preferenceLabel)
          .font(.brand(.subheadline))
          .fontWeight(.medium)

        Text(valueDescription)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }

      Spacer()

      if preference.isDealbreaker {
        Text("DEALBREAKER")
          .font(.brand(.caption))
          .bold()
          .foregroundStyle(.white)
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background(Color.Brand.red600)
          .clipShape(.rect(cornerRadius: 4))
      }

      Button {
        onToggleDealbreaker()
      } label: {
        Image(systemName: preference.isDealbreaker ? "exclamationmark.triangle.fill" : "exclamationmark.triangle")
          .foregroundStyle(preference.isDealbreaker ? Color.errorRed : Color.iconGray)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(preference.isDealbreaker ? String(localized: "Remove dealbreaker") : String(localized: "Mark as dealbreaker"))
    }
    .accessibilityElement(children: .contain)
  }

  private var categoryIcon: String {
    switch preference.category {
    case .location: return "mappin.circle.fill"
    case .academic: return "book.fill"
    case .program: return "sportscourt.fill"
    case .custom: return "star.fill"
    }
  }

  private var categoryColor: Color {
    switch preference.category {
    case .location: return Color.accentPrimary
    case .academic: return .green
    case .program: return .orange
    case .custom: return Color.Category.gold
    }
  }

  private var preferenceLabel: String {
    switch preference.type {
    case "max_distance_miles": return String(localized: "Max distance")
    case "preferred_regions": return String(localized: "Preferred regions")
    case "preferred_states": return String(localized: "Preferred states")
    case "min_academic_rating": return String(localized: "Min academic rating")
    case "school_size": return String(localized: "School size")
    case "division": return String(localized: "Division")
    case "conference_type": return String(localized: "Conference type")
    case "scholarship_required": return String(localized: "Scholarship required")
    case "must_have": return String(localized: "Must have")
    case "nice_to_have": return String(localized: "Nice to have")
    default: return preference.type
    }
  }

  private var valueDescription: String {
    switch preference.value {
    case .string(let str):
      return str
    case .int(let num):
      if preference.type == "max_distance_miles" {
        return String(localized: "\(num) miles")
      }
      return "\(num)"
    case .bool(let bool):
      return bool ? String(localized: "Yes") : String(localized: "No")
    case .stringArray(let arr):
      return arr.joined(separator: ", ")
    }
  }
}
