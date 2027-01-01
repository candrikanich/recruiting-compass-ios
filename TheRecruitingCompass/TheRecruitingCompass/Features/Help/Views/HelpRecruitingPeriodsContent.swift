import SwiftUI

/// "Recruiting periods explained": every period, what coaches can do in it and the catches. The words and rules come
/// from `RecruitingRules`. Mirrors web `pages/help/recruiting-periods.vue`, including its list on a phone and grid
/// on a wide screen.
struct HelpRecruitingPeriodsContent: View {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  /// Web's order, loosest first.
  static let periodTypes: [PeriodType] = [.contact, .evaluation, .quiet, .dead, .recruitingShutdown]

  /// Six columns need the width, and stop fitting at the accessibility text sizes.
  private var showsGrid: Bool { horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize }

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      note(String(localized: """
        The NCAA splits the year into periods that limit what Division I and II coaches can do. You can write to a \
        coach at any time. The periods only limit the coach.
        """))
      periods
      if showsGrid { grid }
      catches
      otherDivisions
      source
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  static func answer(_ rule: PeriodRule, _ activity: CoachActivity) -> String {
    rule.allows.contains(activity) ? String(localized: "Yes") : String(localized: "No")
  }

  /// What VoiceOver says for one answer, so no cell depends on its row or column to make sense.
  static func spoken(_ rule: PeriodRule, _ activity: CoachActivity) -> String {
    "\(rule.label). \(activity.label): \(answer(rule, activity))"
  }

  @ViewBuilder
  private var periods: some View {
    VStack(alignment: .leading, spacing: 12) {
      HelpSectionHeader(title: String(localized: "The five periods"))
      ForEach(Self.periodTypes, id: \.self) { type in
        let rule = RecruitingRules.rule(for: type)
        VStack(alignment: .leading, spacing: 8) {
          Text(rule.label)
            .font(.brand(.body, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
          note(rule.definition)
          if !showsGrid {
            ForEach(CoachActivity.allCases, id: \.self) { activity in
              HStack(alignment: .firstTextBaseline, spacing: 8) {
                icon(rule, activity)
                // Keeps "DM" in capitals.
                note("\(Self.answer(rule, activity)): \(activity.label.prefix(1).lowercased() + activity.label.dropFirst())")
              }
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(Self.spoken(rule, activity))
            }
          }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(.rect(cornerRadius: 12))
      }
    }
  }

  @ViewBuilder
  private var grid: some View {
    VStack(alignment: .leading, spacing: 12) {
      HelpSectionHeader(title: String(localized: "What coaches can do in each period"))
      Grid(alignment: .top, horizontalSpacing: 8, verticalSpacing: 12) {
        GridRow {
          Text("Coaches can")
            .font(.brand(.subheadline, weight: .semibold))
            .gridColumnAlignment(.leading)
          ForEach(Self.periodTypes, id: \.self) { type in
            Text(RecruitingRules.rule(for: type).label.replacing(" period", with: ""))
              .font(.brand(.subheadline, weight: .semibold))
              .multilineTextAlignment(.center)
          }
        }
        .accessibilityHidden(true)
        Divider()
        ForEach(CoachActivity.allCases, id: \.self) { activity in
          GridRow {
            note(activity.label)
              .accessibilityHidden(true)
            ForEach(Self.periodTypes, id: \.self) { type in
              let rule = RecruitingRules.rule(for: type)
              VStack(spacing: 4) {
                icon(rule, activity)
                Text(Self.answer(rule, activity)).font(.brand(.subheadline, weight: .medium))
              }
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(Self.spoken(rule, activity))
            }
          }
          Divider()
        }
      }
    }
  }

  @ViewBuilder
  private func icon(_ rule: PeriodRule, _ activity: CoachActivity) -> some View {
    let isAllowed = rule.allows.contains(activity)
    Image(systemName: isAllowed ? "checkmark.circle.fill" : "xmark.circle.fill")
      .foregroundStyle(isAllowed ? Color.accentPrimary : Color.secondaryText)
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var catches: some View {
    VStack(alignment: .leading, spacing: 12) {
      HelpSectionHeader(title: String(localized: "A yes isn't the whole story"))
      bullet(String(localized: "Your grade and sport matter too."), String(localized: """
        In Division I, the NCAA sets the first date coaches can call, message or meet you. Before that date, they \
        may not be able to write back, even when the period allows it.
        """))
      bullet(String(localized: "Division II is different."), RecruitingRules.d2FirstContactText)
      bullet(String(localized: "Some sports have stricter rules."), String(localized: """
        For example, women's basketball coaches can't message you during July evaluation periods. Each school's page \
        points out the limits we know about for your sport.
        """))
      bullet(String(localized: "Signing can change things."), String(localized: """
        Some limits lift for a school once you've signed with it. Ask the school what applies.
        """))
      bullet(String(localized: "Men's basketball uses a different name."), String(localized: """
        Its "recruiting period" works like a contact period.
        """))
    }
  }

  @ViewBuilder
  private var otherDivisions: some View {
    VStack(alignment: .leading, spacing: 8) {
      HelpSectionHeader(title: String(localized: "Division III, NAIA and junior colleges"))
      ForEach([Division.d3, .naia, .juco], id: \.self) { note(RecruitingRules.divisionNote($0)) }
    }
  }

  @ViewBuilder
  private var source: some View {
    let rules = RecruitingRules.periodRulesSource
    VStack(alignment: .leading, spacing: 4) {
      note(PeriodCardContent.disclaimer)
      if let url = URL(string: rules.url) {
        Link(destination: url) {
          Text(rules.label)
            .font(.brand(.subheadline))
            .underline()
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
        }
        .foregroundStyle(Color.accentPrimary)
      }
      note(String(localized: "Last verified \(PeriodCardContent.longDay(rules.verifiedOn))"))
    }
  }

  @ViewBuilder
  private func bullet(_ lead: String, _ text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(verbatim: "\u{2022}").accessibilityHidden(true)
      Text("\(Text(lead).fontWeight(.semibold)) \(Text(text))")
        .fixedSize(horizontal: false, vertical: true)
    }
    .font(.brand(.subheadline))
  }

  @ViewBuilder
  private func note(_ text: String) -> some View {
    Text(verbatim: text)
      .font(.brand(.subheadline))
      .fixedSize(horizontal: false, vertical: true)
  }
}
