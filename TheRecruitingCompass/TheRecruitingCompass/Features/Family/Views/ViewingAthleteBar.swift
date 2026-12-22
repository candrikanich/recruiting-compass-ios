import SwiftUI

/// "Viewing Sam's recruiting": whose data a parent is looking at, on Home, Tasks and Timeline. A parent with more
/// than one athlete is in one family per athlete, so the family switcher sits beside the line.
struct ViewingAthleteBar: View {
  let athleteFullName: String?
  /// Tasks and Timeline explain the one thing that stays with the athlete.
  var showsTaskNote = false
  var choices: [FamilySelection.Choice] = []
  var selectedFamilyId: String?
  var onSwitch: (String) -> Void = { _ in }

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  static func line(athleteFullName: String?) -> String {
    let name = ParentRestriction.firstName(athleteFullName) ?? ParentRestriction.fallbackAthleteName
    return String(localized: "Viewing \(name)'s recruiting")
  }

  static func taskNote(athleteFullName: String?) -> String {
    let name = ParentRestriction.firstName(athleteFullName) ?? ParentRestriction.fallbackAthleteName
    return String(localized: "Only \(name) can mark tasks complete.")
  }

  var body: some View {
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(spacing: 10))
    layout {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Image(systemName: "eye")
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(Self.line(athleteFullName: athleteFullName))
            .font(.brand(.subheadline, weight: .semibold))
          if showsTaskNote {
            Text(Self.taskNote(athleteFullName: athleteFullName))
              .font(.brand(.caption))
          }
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("viewing-athlete")
      .frame(maxWidth: .infinity, alignment: .leading)

      if choices.count > 1 { switcher }
    }
    .foregroundStyle(Color.Surface.onBrandTint)
    .padding(.horizontal)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.brandTint)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Color.Surface.brandTintBorder).frame(height: 1)
    }
  }

  @ViewBuilder
  private var switcher: some View {
    Menu {
      Picker("Athlete", selection: Binding(get: { selectedFamilyId ?? "" }, set: { onSwitch($0) })) {
        ForEach(choices) { choice in
          Text(choice.label).tag(choice.id)
        }
      }
    } label: {
      HStack(spacing: 4) {
        Text("Switch")
        Image(systemName: "chevron.up.chevron.down")
          .imageScale(.small)
          .accessibilityHidden(true)
      }
      .font(.brand(.subheadline, weight: .semibold))
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
    }
    .accessibilityLabel("Switch athlete")
    .accessibilityValue(choices.first { $0.id == selectedFamilyId }?.label ?? "")
    .accessibilityInputLabels([String(localized: "Switch"), String(localized: "Switch athlete")])
    .accessibilityIdentifier("family_switcher")
  }
}

#Preview {
  VStack {
    ViewingAthleteBar(athleteFullName: "Sam Rivera")
    ViewingAthleteBar(
      athleteFullName: "Sam Rivera", showsTaskNote: true,
      choices: [.init(id: "1", label: "Sam's Family"), .init(id: "2", label: "Alex's Family")], selectedFamilyId: "1")
  }
}
