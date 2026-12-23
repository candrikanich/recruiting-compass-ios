import Foundation

/// Reads a camp page into an event draft. A field is filled in only when the page states it clearly; anything less
/// certain is left blank or offered as a choice. The rules and the pages behind them are in
/// planning/2026-12-22-share-extension-design.md.
struct SharedPageParser {
  /// `title` is the item's title: the page's own unless the user changed it while sharing.
  static func draft(page: SharedPage?, title: String, url: URL?, sharedAt: Date) -> EventDraft {
    var data = CreateEventData()
    data.startDate = nil
    data.url = url?.absoluteString ?? ""
    data.eventSource = .webSearch

    // An untitled link is listed under its web address, which isn't an event's name.
    let page = page.map { $0.title == url?.host() ? SharedPage(title: "", headings: $0.headings, text: $0.text) : $0 }
    let title = title == url?.host() ? "" : title
    let parser = SharedPageParser(page: page ?? SharedPage(title: title, headings: [], text: ""), sharedAt: sharedAt)
    let userTitle = page.map { $0.title != title } ?? false ? title : nil
    let clearDate = parser.clearDate
    if let clearDate {
      data.startDate = clearDate.start
      data.endDate = clearDate.end
    }
    let listsSeveralEvents = clearDate == nil && parser.listsSeparateDates
    data.name = userTitle ?? (listsSeveralEvents ? "" : parser.name)
    data.type = type(from: data.name)
    data.cost = parser.cost
    let place = parser.place
    data.address = place.address
    data.city = place.city
    data.state = place.state
    return EventDraft(data: data, dateChoices: clearDate == nil ? parser.dateChoices : [])
  }

  // MARK: Reading

  private struct Mention {
    let line: Int
    let date: PageDate
    var mayBeDeadline = false
  }

  private let page: SharedPage
  /// Trimmed, without blank lines.
  private let lines: [String]
  private let reader: PageDateReader
  private let today: Date
  /// Every date that isn't a deadline, in page order.
  private let mentions: [Mention]
  /// The ones that haven't started yet, or start today.
  private let upcoming: [Mention]

  private init(page: SharedPage, sharedAt: Date) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let today = calendar.startOfDay(for: sharedAt)
    let reader = PageDateReader(calendar: calendar, today: today)
    let lines = Self.lines(of: page.text)
    let mentions = Self.mentions(in: lines, reader: reader)
    self.page = page
    self.lines = lines
    self.reader = reader
    self.today = today
    self.mentions = mentions
    upcoming = mentions.filter { $0.date.start >= today }
  }

  /// Some patterns take far longer on very long lines, which only broken or hostile pages have.
  private static let maxLineLength = 1_000
  /// Ryzer runs each label into the value before it: "Allendale, MIEVENT DATE(S)".
  private static let gluedLabel = regex(
    #"(?<=\S)(?=EVENT DATE\(S\)|REGISTER BY\s*$|ALLIANZ REGISTRATION)|(?<=[0-9+]|, [A-Z]{2})(?=(?:GRADES|AGES)\s*$)"#,
    options: .anchorsMatchLines)

  private static func lines(of text: String) -> [String] {
    let text = text.replacingOccurrences(of: "\u{00A0}", with: " ")
    let split = gluedLabel.stringByReplacingMatches(
      in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "\n")
    return split.split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces).prefix(maxLineLength) }
      .filter { !$0.isEmpty }.map(String.init)
  }

  // MARK: Dates

  private static let maxLabelLength = 40
  private static let deadline = regex([
    #"deadline|refund|cancel|last day|posted|published|updated|expires|\bborn\b|\bdue\b|©|copyright|\brsvp\b"#,
    #"registration (?:is )?(?:now )?(?:opens|begins|starts|ends|closes)"#,
    #"(?:register|registered|registration|sign[- ]?up)\b.{0,30}\b(?:by|before|until|through)\b"#,
    #"\b(?:by|before|until) (?:[a-z]+day,? )?(?:the )?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec|\d{1,2}/)"#,
    #"early[- ](?:bird|price|registration)|prices? (?:increases?|goes? up|changes?)|rain date|make-?up date"#,
    #"11:59|midnight"#
  ].joined(separator: "|"))
  private static let dateLabel = #"(?:(?:event|camp|clinic|showcase) )?dates?(?:\(s\))?(?:\s*(?:&|and|/)\s*times?)?|when"#
  private static let dateLabelAlone = regex("^(?:\(dateLabel))\\s*:?$")
  private static let dateLabelBeforeValue = regex("^(?:\(dateLabel))(?:\\s*[:\\t]|\\s+[-–—]\\s)")
  /// Often a hotel booking or a season, so never proof of when the event is.
  private static let startOrEndDate = regex(#"^(?:start|end) date"#)

  private static let longestEvent: TimeInterval = 60 * 24 * 60 * 60

  /// Every date that isn't a deadline. Beside deadline wording, only the event's own date is kept:
  /// "January 16, 2027. Register by January 10, 2027".
  private static func mentions(in lines: [String], reader: PageDateReader) -> [Mention] {
    lines.indices.flatMap { index -> [Mention] in
      let line = lines[index]
      let above = index > 0 ? lines[index - 1] : ""
      let hasLabel = dateLabelBeforeValue.matches(line) || dateLabelAlone.matches(above)
      let isUnderDeadline = isUnderDeadlineLabel(index, in: lines, reader: reader)
      guard hasLabel || !isUnderDeadline else { return [] }
      guard let wording = deadline.firstRange(in: line) else {
        return reader.dates(in: line).map { Mention(line: index, date: $0, mayBeDeadline: isUnderDeadline) }
      }
      let before = reader.dates(in: String(line[..<wording.lowerBound]))
      let after = reader.dates(in: String(line[wording.lowerBound...]))
      guard let eventStart = before.map(\.start).min() else { return [] }
      if !after.isEmpty, after.allSatisfy({ $0.end <= eventStart }) {
        return before.map { Mention(line: index, date: $0, mayBeDeadline: isUnderDeadline) }
      }
      return hasLabel ? (before + after).map { Mention(line: index, date: $0, mayBeDeadline: true) } : []
    }
  }

  private static let refundPolicy = regex(#"^no refunds?\W*$"#)

  /// "Registration deadline" on its own line, with or without a date label between it and this one.
  private static func isUnderDeadlineLabel(_ index: Int, in lines: [String], reader: PageDateReader) -> Bool {
    let isUnderDateLabel = index > 0 && dateLabelAlone.matches(lines[index - 1])
    let label = isUnderDateLabel ? index - 2 : index - 1
    guard lines.indices.contains(label), lines[label].count <= maxLabelLength else { return false }
    return deadline.matches(lines[label]) && !refundPolicy.matches(lines[label]) && reader.dates(in: lines[label]).isEmpty
  }

  private static let changedDate = regex(#"\b(?:postponed|rescheduled|new dates?)\b"#)
  private static let cancelled = regex(#"\bcancell?ed\b"#)
  /// "Refunded if camp is cancelled" and "Registrations cancelled by May 1" are policies, not news about this event.
  private static let cancellationPolicy = regex(
    #"\b(?:if|unless|when|once|should|in case|in the event|may be|can be|can ?not|can't|must be|will be|not|never|policy)\b"#
      + #"|refund|registration|\border|\bcredit"#)

  private static func saysCancelled(_ line: String) -> Bool {
    cancelled.matches(line) && !cancellationPolicy.matches(line)
  }

  /// Something here may give the event another date than this one, or none at all.
  private func mayHaveAnotherDate(than date: PageDate) -> Bool {
    lines.indices.contains { index in
      let line = lines[index]
      if Self.changedDate.matches(line) || Self.saysCancelled(line) { return true }
      guard !Self.isUnderDeadlineLabel(index, in: lines, reader: reader) else { return false }
      let wording = Self.deadline.firstRange(in: line)?.lowerBound ?? line.endIndex
      let beforeWording = String(line[..<wording])
      let dates = reader.dates(in: beforeWording)
      // Without a year, "January 10th, 17th, 24th" is this event's series as long as it names this date.
      let isSeries = dates.contains { $0.overlaps(date) }
      // "Session 2: January 20 (no refunds)" isn't a deadline: those come before the event.
      return reader.hasUnreadDate(beforeWording) || dates.contains { $0.start > date.end && ($0.hasYear || !isSeries) }
    }
  }

  /// The event's date, when the page labels exactly one and nothing else on the page disagrees. A date without a label is
  /// never filled in: under the main heading it can just as well be a publish date, a payment date or a sale date.
  private var clearDate: PageDate? {
    guard !mentions.contains(where: { $0.date.isContradictory }) else { return nil }
    let labeled = mentions.filter { isLabeled($0) && $0.date.hasYear }
    guard let first = labeled.first,
          labeled.allSatisfy({ $0.date == first.date && !$0.mayBeDeadline }),
          first.date.start >= today,
          first.date.end.timeIntervalSince(first.date.start) <= Self.longestEvent,
          !mayHaveAnotherDate(than: first.date) else { return nil }

    let others = mentions.filter { !Self.startOrEndDate.matches(lines[$0.line]) }
    // Another full date means a list of events, a schedule or a longer event than the label says.
    guard others.allSatisfy({ !$0.date.hasYear || $0.date.end < today || first.date.contains($0.date) }),
          others.allSatisfy({ $0.line > first.line || $0.date.hasYear || $0.date.overlaps(first.date) }),
          !others.contains(where: { runsLonger($0, than: first.date) }) else { return nil }
    // Below, a series may list its other days ("January 10th, 17th, 24th"), as long as this one is among them.
    let below = others.filter { $0.line > first.line }
    let isInSeries = below.allSatisfy { other in
      below.contains { $0.line == other.line && $0.date.overlaps(first.date) }
    }
    return isInSeries ? first.date : nil
  }

  private static let laterDay = regex(#"^day (?:[2-9]|two|three)\b"#)

  /// "Runs January 16th-17th" or "Day 2: January 17th" on a page whose label gives only the 16th.
  private func runsLonger(_ mention: Mention, than date: PageDate) -> Bool {
    guard !date.contains(mention.date), !mention.date.hasYear else { return false }
    return mention.date.overlaps(date) || Self.laterDay.matches(lines[mention.line])
  }

  /// The label's value has to be the date, so "Date: Applications open January 10, 2027" doesn't count.
  private func isLabeled(_ mention: Mention) -> Bool {
    let line = lines[mention.line]
    if Self.dateLabelBeforeValue.matches(line) {
      return reader.isOnlyAboutDate(Self.dateLabelBeforeValue.removingMatches(from: line))
    }
    return mention.line > 0 && Self.dateLabelAlone.matches(lines[mention.line - 1]) && reader.isOnlyAboutDate(line)
  }

  /// Dates that don't touch each other. One day of a longer event isn't an event of its own.
  private var listsSeparateDates: Bool {
    let dates = upcoming.filter { $0.date.hasYear && !Self.startOrEndDate.matches(lines[$0.line]) }.map(\.date)
    return dates.contains { date in dates.contains { !$0.overlaps(date) } }
  }

  // MARK: Choices

  private static let maxChoices = 12
  private static let maxContextLength = 90
  private static let noise = regex(
    #"^(?:register(?: now| for (?:an|this) event)?!?|more info|sign up|details|view details|\$[\d,. $–-]+)$"#)

  private var dateChoices: [EventDateChoice] {
    let fullRanges = upcoming.filter { $0.date.hasYear && $0.date.start != $0.date.end }
    var seen: Set<[Date]> = []
    return upcoming
      .filter { mention in
        // "January 23rd" inside "January 23-24, 2027" is one day of the same event.
        mention.date.hasYear || !fullRanges.contains { $0.date.overlaps(mention.date) }
      }
      .filter { seen.insert([$0.date.start, $0.date.end]).inserted }
      .sorted { ($0.date.start, $0.date.end) < ($1.date.start, $1.date.end) }
      .prefix(Self.maxChoices)
      .map { mention in
        EventDateChoice(
          start: mention.date.start, end: mention.date.end == mention.date.start ? nil : mention.date.end,
          context: context(of: mention.line))
      }
  }

  /// The line itself when it says more than the date, else the closest text above and below. Some sites put the
  /// event's name before its date and others after, so both are shown.
  private func context(of line: Int) -> String {
    let isOnlyDate = reader.isOnlyDate(lines[line])
    guard isOnlyDate else { return shortened(lines[line]) }
    func isUseful(_ index: Int) -> Bool {
      lines.indices.contains(index) && !Self.noise.matches(lines[index]) && !Self.dateLabelAlone.matches(lines[index])
        && !Self.genericHeading.matches(lines[index]) && reader.dates(in: lines[index]).isEmpty
    }
    let above = [line - 1, line - 2].first(where: isUseful)
    let below = [line + 1, line + 2].first(where: isUseful)
    return [above, below].compactMap { $0 }.map { shortened(lines[$0]) }.joined(separator: " · ")
  }

  private func shortened(_ text: String) -> String {
    text.count <= Self.maxContextLength ? text : text.prefix(Self.maxContextLength).trimmingCharacters(in: .whitespaces) + "…"
  }

  // MARK: Name and type

  private static let genericHeading = regex(
    #"^(?:upcoming|events?|event schedule|schedule|camps?|clinics?|calendar|home|register|registration|welcome)"#
      + #"(?:\s+(?:events?|camps?|clinics?|schedule|dates))?$"#)
  private static let ryzerTitle = regex(#"^View (.+) Details$"#)
  private static let trailingDate = regex(#"\s*[|:,–—-]\s*[a-z]+\.?\s+\d{1,2}(?:st|nd|rd|th)?(?:,?\s+\d{4})?\s*$"#)

  private var name: String {
    let labeled = lines.firstIndex { $0.caseInsensitiveCompare("Event Name") == .orderedSame }
      .flatMap { lines.indices.contains($0 + 1) ? lines[$0 + 1] : nil }
    let heading = page.headings.first.map { Self.lines(of: $0).joined(separator: " ") }
    let title = Self.ryzerTitle.groups(in: page.title).first?.first ?? page.title
    let name = [labeled, heading, title].compactMap { $0 }.first { !$0.isEmpty } ?? ""
    guard !Self.genericHeading.matches(name) else { return "" }
    return withoutTrailingDate(name)
  }

  private func withoutTrailingDate(_ name: String) -> String {
    let short = Self.trailingDate.removingMatches(from: name)
    // Only a real date comes off: "Camp - Session 2" keeps its ending.
    return short.isEmpty || reader.dates(in: String(name.dropFirst(short.count))).isEmpty ? name : short
  }

  private static func type(from name: String) -> EventType? {
    let isCamp = name.localizedCaseInsensitiveContains("camp")
    let isShowcase = name.localizedCaseInsensitiveContains("showcase")
    guard isCamp != isShowcase else { return nil }
    return isCamp ? .camp : .showcase
  }

  // MARK: Cost

  private static let costLabel = regex(#"^(?:(?:camp|event|registration) )?(?:cost|fees?|price|tuition)\s*(?::|-|–|\$)"#)
  private static let brackets = regex(#"\([^)]*\)"#)
  private static let partOfCost = regex(
    #"per (?:\w+ )?(?:session|hour|day|night)|/\s*(?:session|hour|day|night)|\beach\b|deposit|half[- ]day"#
      + #"|\b(?:early|before|after|late|from|starting|until|by|off|discount|processing|commuters?|overnight)\b"#)
  private static let addOn = regex(#"optional|add-on"#)
  private static let priceRange = regex(#"\$\s*[\d,.]+\s*(?:-|–|—|to|\+|/)\s*\$?\d"#)
  private static let amount = regex(#"\$\s*(\d[\d,]*(?:\.\d{2})?)"#)

  /// The one amount written beside a cost label, in the form the cost field saves.
  private var cost: String {
    let labeled = lines.indices.filter { Self.costLabel.matches(lines[$0]) && !Self.addOn.matches(lines[$0]) }
    guard !labeled.contains(where: { Self.partOfCost.matches(lines[$0]) || hasSeveralPrices(at: $0) }) else { return "" }
    let distinct = Set(labeled.flatMap { amounts(at: $0) })
    return distinct.count == 1 ? distinct.first ?? "" : ""
  }

  /// A price range, or another price in the next few lines that isn't an extra.
  private func hasSeveralPrices(at line: Int) -> Bool {
    if Self.priceRange.matches(Self.brackets.removingMatches(from: lines[line])) { return true }
    return (line + 1...line + 3).filter(lines.indices.contains).contains { next in
      !Self.costLabel.matches(lines[next]) && !Self.addOn.matches(lines[next]) && !amounts(at: next).isEmpty
    }
  }

  private func amounts(at line: Int) -> [String] {
    Self.amount.groups(in: Self.brackets.removingMatches(from: lines[line]))
      .map { $0[0].replacingOccurrences(of: ",", with: "") }
  }

  // MARK: Place

  /// The street starts at its house number, not at a year or time before it: "January 16, 2027 at 1800 Perimeter Rd".
  private static let address = regex(
    #"(?<![\d:/])(?!\d+\s+(?:(?i:at|to|[ap]\.?m\.?)\b|\d|[-–]))(\d{1,6}\s+[^,|:]{2,60}),"#
      + #"\s*([A-Za-z][A-Za-z .'-]*),\s*([A-Z]{2})\s+\d{5}\b"#, options: [])
  /// The last "City, ST" on the line, after any venue: "Smith Field, Boise, ID".
  private static let cityAndState = regex(
    #"^(?:.*(?:[,|:]|\s[–-])\s*)?([A-Za-z][A-Za-z .']*(?:-[A-Za-z][A-Za-z .']*)*),\s*([A-Z]{2})$"#, options: [])
  private static let locationLabel = regex(#"^(?:(?:camp|event) )?(?:location|where|venue|site)\s*(?:[:\t]|$)"#)
  private static let locationLabelAlone = regex(#"^[a-z ]+:?$"#)
  private static let venueWord = #"stadium|field|fieldhouse|park|center|complex|school|academy|arena|gym|university|college"#
  /// "2027 Smith Stadium " in "January 16, 2027 Smith Stadium 123 Main St".
  private static let venueBeforeStreet = regex("^.*\\b(?:\(venueWord))\\s+(?=\\d+\\s+[a-z])")
  /// A venue run together with its city: "Jesuit High School Tampa". "College Park" and "Center Valley" are cities.
  private static let venueInCity = regex(
    #"\b(?:stadium|field|fieldhouse|complex|school|academy|arena|gym)\b|\buniversity of\b"#
      + #"|\S\s+(?:park|center|university|college)\s+\S"#)
  private static let otherPlace = regex(
    #"hotel|\binn\b|parking|accommodation|lodging|\bmail|\bchecks?\b|\boffices?\b|headquarters|\bcontact\b|©|copyright"#)

  private struct Place: Hashable {
    var address = ""
    var city = ""
    var state = ""
  }

  private var place: Place {
    let labeledLines = lines.indices.filter { Self.locationLabel.matches(lines[$0]) }
      .map { Self.locationLabelAlone.matches(lines[$0]) ? $0 + 1 : $0 }.filter(lines.indices.contains)
    // A second address right below the first means the event uses both.
    let labeledAddresses = Set(labeledLines.filter { !addresses(at: $0).isEmpty }.flatMap { addresses(at: $0) + addresses(at: $0 + 1) })
    if labeledAddresses.count == 1, let only = labeledAddresses.first { return only }

    let everyAddress = Set(lines.indices.flatMap(addresses))
    let labeledCity = labeledLines.lazy.compactMap { line in
      Self.cityAndState.groups(in: lines[line]).first.map { Place(city: cityName($0[0]), state: $0[1]) }
    }.first
    guard let labeledCity else { return everyAddress.count == 1 ? everyAddress.first ?? Place() : Place() }
    // An address somewhere else is probably the organizer's.
    if everyAddress.count == 1, let only = everyAddress.first, only.state == labeledCity.state,
       labeledCity.city.lowercased().hasSuffix(only.city.lowercased()) { return only }
    return Self.venueInCity.matches(labeledCity.city) ? Place(state: labeledCity.state) : labeledCity
  }

  private func addresses(at line: Int) -> [Place] {
    guard lines.indices.contains(line) else { return [] }
    let isOtherPlace = Self.otherPlace.matches(lines[line])
      || (line > 0 && lines[line - 1].count <= Self.maxLabelLength && Self.otherPlace.matches(lines[line - 1]))
    guard !isOtherPlace else { return [] }
    return Self.address.groups(in: lines[line]).map { groups in
      Place(address: Self.venueBeforeStreet.removingMatches(from: groups[0]), city: cityName(groups[1]), state: groups[2])
    }
  }

  private func cityName(_ city: String) -> String {
    city == city.uppercased() ? city.capitalized : city
  }
}

private let weekdayOrMonth = regex("^(?:[a-z]+day|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*)$")

private extension PageDateReader {
  /// Only a date, perhaps with a weekday, and nothing that says what it is for.
  func isOnlyDate(_ line: String) -> Bool {
    guard !dates(in: line).isEmpty else { return false }
    let joiners = ["st", "nd", "rd", "th", "to", "through", "and"]
    return line.lowercased().split { !$0.isLetter }.map(String.init)
      .allSatisfy { joiners.contains($0) || weekdayOrMonth.matches($0) }
  }
}
