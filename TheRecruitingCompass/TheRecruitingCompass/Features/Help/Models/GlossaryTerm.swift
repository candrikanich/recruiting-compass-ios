//
//  GlossaryTerm.swift
//  TheRecruitingCompass
//
//  Recruiting glossary terms, ported from web's components/Help/glossaryTerms.ts.
//

import Foundation

struct GlossaryTerm: Identifiable, Hashable {
  let id: String
  let term: String
  let definition: String
}

enum GlossaryTerms {
  /// The app's own words. Web shows the same terms and definitions (appTerms.ts); change both or neither.
  static let app = sorted(appTerms)
  static let recruiting = sorted(recruitingTerms)

  private static func sorted(_ terms: [GlossaryTerm]) -> [GlossaryTerm] {
    terms.sorted { $0.term.localizedStandardCompare($1.term) == .orderedAscending }
  }

  private static let appTerms: [GlossaryTerm] = [
    GlossaryTerm(
      id: "app-family-code",
      term: "Family Code",
      definition: "The code that lets someone join your family without an email invite. It's in Settings, under Family "
        + "management."
    ),
    GlossaryTerm(
      id: "app-favorite",
      term: "Favorite",
      definition: "A school you've starred. You can filter your school list to favorites. Starring a school doesn't "
        + "change its status."
    ),
    GlossaryTerm(
      id: "app-forwarded-emails",
      term: "Forwarded emails",
      definition: "Emails from coaches that your family forwarded to its own address in the app. Each one waits for "
        + "you to review it, then you log it as an interaction or discard it."
    ),
    GlossaryTerm(
      id: "app-interaction",
      term: "Interaction",
      definition: "One contact between your family and a school or coach, such as an email, a call, a text or a visit. "
        + "Log each one to keep the history in one place."
    ),
    GlossaryTerm(
      id: "app-next-up",
      term: "Next up",
      definition: "The list at the top of Home that shows what to do now, most important first."
    ),
    GlossaryTerm(
      id: "app-pace",
      term: "Pace",
      definition: "How this year is going, based on finished tasks, how recently you talked with coaches, and how many "
        + "of your schools you've contacted. It appears once you've added a coach and logged an interaction."
    ),
    GlossaryTerm(
      id: "app-plan",
      term: "Plan (recruiting)",
      definition: "The steps for each school year, from freshman to senior. Your year comes from your graduation year "
        + "and moves up every July 1. After committing is the last stage. Timeline shows the whole plan."
    ),
    GlossaryTerm(
      id: "app-public-profile",
      term: "Public profile",
      definition: "A page about the athlete that coaches can open from a link, without an account. It exists only if "
        + "your family publishes it."
    ),
    GlossaryTerm(
      id: "app-read-only-plan",
      term: "Read-only plan",
      definition: "What an account has when its free trial or subscription ends. You can view and export your data and "
        + "mark tasks complete, but you can't add or change your other recruiting information until a parent "
        + "chooses a plan."
    ),
    GlossaryTerm(
      id: "app-school-status",
      term: "School status",
      definition: "Where you are with a school. Researching: you're still learning about it. Contacted: an interaction "
        + "has been logged. Visiting: visits or camps are planned or done. Offer received: the school made an "
        + "offer. Committed: this is the school you chose. Not pursuing: you've stopped considering it. Only "
        + "the move to Contacted happens by itself; you set the others."
    ),
    GlossaryTerm(
      id: "app-since-you-were-away",
      term: "Since you were away",
      definition: "A short summary on Home when you come back after 3 or more days. It shows what's new and what's "
        + "coming up in the next 14 days."
    )
  ]

  private static let recruitingTerms: [GlossaryTerm] = [
    GlossaryTerm(
      id: "committable",
      term: "Committable Offer",
      definition: "A scholarship or roster-spot offer the athlete can accept, as opposed to general interest."
    ),
    GlossaryTerm(
      id: "contact-period",
      term: "Contact Period",
      definition: RecruitingRules.rule(for: .contact).definition
    ),
    GlossaryTerm(
      id: "dead-period",
      term: "Dead Period",
      definition: RecruitingRules.rule(for: .dead).definition
    ),
    GlossaryTerm(
      id: "eval-period",
      term: "Evaluation Period",
      definition: RecruitingRules.rule(for: .evaluation).definition
    ),
    GlossaryTerm(
      id: "grayshirt",
      term: "Grayshirting",
      definition: "Delaying enrollment (and scholarship start) by a semester or year, usually to manage a roster's scholarship count."
    ),
    GlossaryTerm(
      id: "letter-of-intent",
      term: "Letter of Intent (LOI)",
      definition: "A binding written agreement between a recruit and a school confirming enrollment and athletic participation."
    ),
    GlossaryTerm(
      id: "official-visit",
      term: "Official Visit",
      definition: "A campus visit paid for (in full or part) by the school, limited to 5 total across a recruit's official visits, one per school."
    ),
    GlossaryTerm(
      id: "preferred-walk-on",
      term: "Preferred Walk-On",
      definition: "A roster spot offered without a scholarship, but with an implicit invitation to try out rather than compete in open tryouts."
    ),
    GlossaryTerm(
      id: "quiet-period",
      term: "Quiet Period",
      definition: RecruitingRules.rule(for: .quiet).definition
    ),
    GlossaryTerm(
      id: "recruiting-calendar",
      term: "Recruiting Calendar",
      definition: "The NCAA's sport-specific schedule of contact, evaluation, quiet, and dead periods and recruiting "
        + "shutdowns that governs when a coach can contact a recruit."
    ),
    GlossaryTerm(
      id: "recruiting-shutdown",
      term: "Recruiting Shutdown",
      definition: RecruitingRules.rule(for: .recruitingShutdown).definition
    ),
    GlossaryTerm(
      id: "redshirt",
      term: "Redshirt",
      definition: "A season in which an athlete practices with the team but doesn't compete, preserving a year of eligibility."
    ),
    GlossaryTerm(
      id: "unofficial-visit",
      term: "Unofficial Visit",
      definition: "A self-funded campus visit with no limit on how many a recruit can take."
    ),
    GlossaryTerm(
      id: "walk-on",
      term: "Walk-On",
      definition: "An athlete who joins a team without an athletic scholarship, typically via open tryouts."
    )
  ]
}
