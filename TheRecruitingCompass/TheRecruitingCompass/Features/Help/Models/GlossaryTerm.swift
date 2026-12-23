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
  /// The app's own words, kept apart from the recruiting terms.
  static let app = sorted(appTerms)
  static let recruiting = sorted(recruitingTerms)

  private static func sorted(_ terms: [GlossaryTerm]) -> [GlossaryTerm] {
    terms.sorted { $0.term.localizedStandardCompare($1.term) == .orderedAscending }
  }

  private static let appTerms: [GlossaryTerm] = [
    GlossaryTerm(
      id: "away-summary",
      term: "Since you were away",
      definition: "A short summary on Home of what changed while you were gone. It appears when you come back after 3 "
        + "or more days."
    ),
    GlossaryTerm(
      id: "family-code",
      term: "Family Code",
      definition: "The code that connects a parent and an athlete to the same family, so they share one recruiting "
        + "plan."
    ),
    GlossaryTerm(
      id: "favorite",
      term: "Favorite",
      definition: "A school you've starred. Use the star to keep the schools you like most easy to find."
    ),
    GlossaryTerm(
      id: "forwarded-emails",
      term: "Forwarded emails",
      definition: "Coach emails you've sent to your family's forwarding address. Review each one, then log it as an "
        + "interaction."
    ),
    GlossaryTerm(
      id: "interaction",
      term: "Interaction",
      definition: "Any contact with a coach: an email, text, call, visit, or conversation at a camp. Log each one to "
        + "keep your history in one place."
    ),
    GlossaryTerm(
      id: "next-up",
      term: "Next up",
      definition: "The list on Home of the most useful things to do now, most important first."
    ),
    GlossaryTerm(
      id: "pace",
      term: "Pace",
      definition: "How this year is going, based on your finished tasks, how recently you've talked with coaches, and "
        + "how many of your schools you've contacted."
    ),
    GlossaryTerm(
      id: "plan",
      term: "Plan",
      definition: "Your recruiting steps for each school year, from freshman year until after committing. It moves up "
        + "a year by itself every July 1."
    ),
    GlossaryTerm(
      id: "public-profile",
      term: "Public profile",
      definition: "A page about the athlete that coaches can open from a link. It only exists if you publish it."
    ),
    GlossaryTerm(
      id: "read-only-plan",
      term: "Read-only plan",
      definition: "What an account becomes when a trial or subscription ends. You can still see and export everything, "
        + "but adding and editing pause until a parent chooses a plan."
    ),
    GlossaryTerm(
      id: "school-status",
      term: "School status",
      definition: "Where you stand with a school: Researching, Contacted, Visiting, Offer received, or Committed. Use "
        + "Not pursuing for a school you've dropped."
    )
  ]

  private static let recruitingTerms: [GlossaryTerm] = [
    GlossaryTerm(
      id: "committable",
      term: "Committable Offer",
      definition: "A scholarship or roster-spot offer the athlete can accept, as opposed to general interest."
    ),
    GlossaryTerm(
      id: "dead-period",
      term: "Dead Period",
      definition: "An NCAA-defined window when a coach cannot have any in-person contact with a recruit, on or off campus."
    ),
    GlossaryTerm(
      id: "eval-period",
      term: "Evaluation Period",
      definition: "An NCAA-defined window when a coach may watch a recruit compete or visit their school, but off-campus, in-person recruiting contact is not allowed."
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
      definition: "An NCAA-defined window when a coach may only have recruiting contact with a recruit on the school's own campus."
    ),
    GlossaryTerm(
      id: "recruiting-calendar",
      term: "Recruiting Calendar",
      definition: "The NCAA's sport-specific schedule of contact, evaluation, quiet, and dead periods that governs when a coach can contact a recruit."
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
