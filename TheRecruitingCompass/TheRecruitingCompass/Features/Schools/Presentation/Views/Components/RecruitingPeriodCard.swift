import SwiftUI

/// The school page's "What coaches can do right now" card. Mirrors web `RecruitingPeriodCard.vue`.
struct RecruitingPeriodCard: View {
  let model: RecruitingPeriodCardViewModel
  let source: PeriodAthleteSource
  /// The school's division, as saved on the school.
  let division: String?
  var now: Date = Date()
  /// Reads the family again before the details, for when the family is what couldn't load.
  let onRetry: () async -> Void
  let onUpdateDetails: () -> Void

  /// The family read behind Try again happens before the model loads, so the card tracks it.
  @State private var isRetrying = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("What coaches can do right now")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)

      switch isRetrying ? .loading : model.phase(for: source) {
      case .loading:
        ProgressView()
          .frame(maxWidth: .infinity, minHeight: 44)
          .accessibilityLabel(String(localized: "Loading athlete details"))
      case .failed:
        failure
      case .loaded(let athlete, let rules):
        loaded(PeriodCardContent.make(
          division: division.flatMap(Division.init(rawValue:)),
          athlete: athlete,
          pickedGender: model.pickedGender,
          pickedSubdivision: model.pickedSubdivision,
          contactRules: rules,
          now: now))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .task(id: source) { await model.load(source) }
  }

  @ViewBuilder
  private var failure: some View {
    paragraph(String(localized: "Couldn't load the athlete's details. Check your connection and try again."))
    Button {
      guard !isRetrying else { return }
      isRetrying = true
      Task {
        await onRetry()
        await model.load(source)
        isRetrying = false
      }
    } label: {
      Text("Try again")
        .font(.brand(.subheadline, weight: .semibold))
        .frame(minHeight: 44)
    }
    .buttonStyle(.bordered)
  }

  @ViewBuilder
  private func loaded(_ content: PeriodCardContent) -> some View {
    if let question = content.question {
      choices(question)
    }

    if let period = content.period {
      headline(period)
      activities(String(localized: "Coaches can"), period.can, symbol: "checkmark.circle.fill",
                 tint: Color.accentPrimary, firstContact: content.firstContact)
      activities(String(localized: "Coaches can't"), period.cannot, symbol: "xmark.circle.fill",
                 tint: Color.secondaryText)
      ForEach(period.notes, id: \.self) { paragraph($0) }
    } else if let message = content.message {
      paragraph(message)
      if content.isSportMissing {
        Button(action: onUpdateDetails) {
          Text("Update athlete details")
            .font(.brand(.subheadline, weight: .semibold))
            .frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
      }
    }

    if let suggestion = content.suggestion {
      VStack(alignment: .leading, spacing: 4) {
        Text("What you can do now")
          .font(.brand(.subheadline, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        paragraph(suggestion)
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.accentPrimary.opacity(0.1))
      .clipShape(.rect(cornerRadius: 8))
    }

    footer(content.sources)
  }

  private func headline(_ period: PeriodCardContent.Period) -> some View {
    let lines = [period.label, period.through, period.next].compactMap(\.self)
    return VStack(alignment: .leading, spacing: 4) {
      Text(period.label).font(.brand(.title3, weight: .bold))
      ForEach(lines.dropFirst(), id: \.self) { line in
        Text(line).font(.brand(.subheadline)).foregroundStyle(Color.secondaryText)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    // One stop for VoiceOver: the period's name with its dates.
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(lines.joined(separator: ". "))
    .accessibilityIdentifier("period-headline")
  }

  @ViewBuilder
  private func activities(
    _ title: String, _ items: [String], symbol: String, tint: Color,
    firstContact: PeriodCardContent.FirstContact? = nil
  ) -> some View {
    if !items.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text(title)
          .font(.brand(.subheadline, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        if let firstContact { firstContactLine(firstContact) }
        ForEach(items, id: \.self) { item in
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(tint)
            paragraph(item)
          }
          // The icon and color only repeat the heading, so the row says yes or no in words.
          .accessibilityElement(children: .ignore)
          .accessibilityLabel("\(title): \(item)")
        }
      }
    }
  }

  @ViewBuilder
  private func firstContactLine(_ line: PeriodCardContent.FirstContact) -> some View {
    paragraph(line.text)
    if let url = URL(string: line.url) {
      link(String(localized: "Check the NCAA's rules"), url)
    }
    if let day = line.verifiedOn {
      caption(String(localized: "Last checked \(PeriodCardContent.longDay(day))"))
    }
  }

  @ViewBuilder
  private func choices(_ question: PeriodCardContent.Question) -> some View {
    paragraph(question.prompt)
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) { choiceButtons(question) }
      VStack(alignment: .leading, spacing: 8) { choiceButtons(question) }
    }
  }

  @ViewBuilder
  private func choiceButtons(_ question: PeriodCardContent.Question) -> some View {
    switch question {
    case .gender:
      choice(String(localized: "Men's"), isPicked: model.pickedGender == "male") { model.pickedGender = "male" }
      choice(String(localized: "Women's"), isPicked: model.pickedGender == "female") { model.pickedGender = "female" }
    case .subdivision:
      ForEach(FootballSubdivision.allCases, id: \.self) { subdivision in
        choice(subdivision.rawValue, isPicked: model.pickedSubdivision == subdivision) {
          model.pickedSubdivision = subdivision
        }
      }
    }
  }

  private func choice(_ title: String, isPicked: Bool, pick: @escaping () -> Void) -> some View {
    Button(action: pick) {
      Text(title)
        .font(.brand(.subheadline, weight: .semibold))
        .foregroundStyle(isPicked ? Color.white : Color.primary)
        .padding(.horizontal, 16)
        .frame(minWidth: 44, minHeight: 44)
        .background(isPicked ? Color.accentFill : Color.Surface.muted)
        .clipShape(.rect(cornerRadius: 8))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isPicked ? .isSelected : [])
  }

  @ViewBuilder
  private func footer(_ sources: [RuleSource]) -> some View {
    Divider()
    caption(PeriodCardContent.disclaimer)
    RecruitingPeriodsLink()
    ForEach(sources, id: \.label) { source in
      if let url = URL(string: source.url) {
        VStack(alignment: .leading, spacing: 0) {
          link(source.label, url)
          caption(String(localized: "Last verified \(PeriodCardContent.longDay(source.verifiedOn))"))
        }
      }
    }
  }

  private func link(_ title: String, _ url: URL) -> some View {
    Link(destination: url) {
      Text(title)
        .font(.brand(.subheadline))
        .underline()
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
    }
    .foregroundStyle(Color.accentPrimary)
  }

  private func paragraph(_ text: String) -> some View {
    Text(text)
      .font(.brand(.subheadline))
      .fixedSize(horizontal: false, vertical: true)
  }

  private func caption(_ text: String) -> some View {
    Text(text)
      .font(.brand(.caption))
      .foregroundStyle(Color.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
  }
}
