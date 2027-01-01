//
//  FaqEntry.swift
//  TheRecruitingCompass
//
//  Frequently asked questions, ported from web's components/Help/faqEntries.ts.
//

import Foundation

struct FaqEntry: Identifiable, Hashable {
  let id: String
  let category: String
  let question: String
  let answer: String
}

enum FaqEntries {
  static let all: [FaqEntry] = [
    FaqEntry(
      id: "cost",
      category: "general",
      question: "How much does The Recruiting Compass cost?",
      answer: """
        It's free right now. Every family that signs up by January 31, 2027 keeps full access free for \
        life, for as long as the family account stays active and we offer the service. No card required. \
        A parent who joined by that date and is still in a founding family can add another athlete's family \
        later, and it's free on the same terms. After the founding window closes, new families get a 30-day \
        free trial, then pricing is per athlete: $99/year or $12.99/month for one athlete, and $147.99/year or \
        $19.49/month for two athletes. \
        These are US prices. For three or more athletes, email support@therecruitingcompass.com.
        """
    ),
    FaqEntry(
      id: "availability",
      category: "general",
      question: "Where can I use it?",
      answer: """
        On the web at myrecruitingcompass.com and on iPhone and iPad — download it from the App Store. \
        Same account and data everywhere.
        """
    ),
    FaqEntry(
      id: "web-vs-ios",
      category: "general",
      question: "What's the difference between the web app and the iOS app?",
      answer: """
        Same account, same data, synced automatically — use whichever is handy. The iOS app covers everyday \
        recruiting work; the Reports page is web-only.
        """
    ),
    FaqEntry(
      id: "sports",
      category: "general",
      question: "What sports do you support?",
      answer: """
        19 sports: baseball, softball, basketball, football, soccer, volleyball, beach volleyball, lacrosse, \
        field hockey, ice hockey, track & field, cross country, swimming, wrestling, rowing, water polo, \
        gymnastics, tennis, and golf. Each has sport-specific positions and performance metrics.
        """
    ),
    FaqEntry(
      id: "calendars",
      category: "coaches",
      question: "How do the recruiting calendars work?",
      answer: """
        Each school's page shows what coaches there can do right now, based on the official 2026-27 NCAA \
        calendars for Division I and II. Division III and the NAIA have no recruiting calendar, but contact rules \
        still apply. We don't have calendar information for junior colleges. Always confirm dates with the NCAA or \
        the school before acting on them.
        """
    ),
    FaqEntry(
      id: "templates",
      category: "coaches",
      question: "What are the communication templates?",
      answer: """
        30+ built-in email and text templates for every stage — introductions, follow-ups, visit requests, \
        thank-you notes, and more. They fill in your name, sport, stats, and school details. Before your \
        sport's NCAA contact window opens, intro templates automatically switch to a pre-window version so \
        your first message fits the rules.
        """
    ),
    FaqEntry(
      id: "recruiting-service",
      category: "general",
      question: "Do I need to hire a recruiting service?",
      answer: """
        No. The Recruiting Compass gives you the tools to manage recruiting yourself. You'll know what to \
        do, when to do it, and how to reach out to coaches — without paying thousands for a service.
        """
    ),
    FaqEntry(
      id: "family",
      category: "family",
      question: "Can parents and athletes share an account?",
      answer: """
        Yes. Parents and athletes join one family account — by email invite or Family Code — and see the \
        same schools, coaches, interactions, and timeline. Each family is built around one \
        athlete; a parent with more than one athlete joins each athlete's family and taps Switch on \
        Home to move between them.
        """
    ),
    FaqEntry(
      id: "parent-before-athlete",
      category: "family",
      question: "I signed up before my athlete. What do I see?",
      answer: """
        Home shows what you can do now: add schools, coaches, camps and showcases, and invite your \
        athlete. It also shows the steps for their grade, which are read-only for you. Once your athlete joins, \
        they see everything you added, and anything they enter themselves replaces the details you gave.
        """
    ),
    FaqEntry(
      id: "family-required",
      category: "family",
      question: "Why am I asked to create or join a family?",
      answer: """
        Every account belongs to a family, which is created for you at signup. If you were invited, you join \
        that family instead. If you're removed from your only family or it is deleted, you'll be asked to \
        create a new one or join one with a Family Code. Invited but still asked to create or join? Open the \
        invite link from your email, or join with a Family Code.
        """
    ),
    FaqEntry(
      id: "privacy",
      category: "account",
      question: "Is my data private?",
      answer: """
        Your recruiting data is private to your family, and we don't sell it. A public athlete profile only \
        exists if you publish one, and you choose who gets the link. You can export your data or delete your \
        account anytime — deletion is final after 30 days, and you can cancel it before then.
        """
    ),
    FaqEntry(
      id: "too-early",
      category: "general",
      question: "I'm a freshman. Is it too early to start?",
      answer: """
        No. The recruiting timeline starts in 9th grade. The earlier you begin tracking schools and building \
        your profile, the more prepared you'll be when coaches start paying attention. Most families wish \
        they'd started sooner.
        """
    ),
    FaqEntry(
      id: "different",
      category: "general",
      question: "How is this different from other recruiting platforms?",
      answer: """
        Most options are either expensive recruiting services that do the work for you, or spreadsheets. The \
        Recruiting Compass is a management tool — structure, templates, calendars, and tracking to run your \
        own recruiting process. You stay in control.
        """
    ),
    FaqEntry(
      id: "why-no-athletic-fit",
      category: "fit-signals",
      question: "Why don't you show an Athletic Fit or Opportunity Fit score?",
      answer: """
        We intentionally don't — only a coach knows what they're looking for and what roster spots are open. \
        A fabricated score would give false confidence. Talk to the coach directly for that read.
        """
    ),
    FaqEntry(
      id: "template-hidden",
      category: "coaches",
      question: "Why did a message template change for a school?",
      answer: """
        Some sports and divisions have an NCAA contact date. Before that window opens, the intro template \
        automatically switches to a pre-window version — it's not a bug, and it never blocks outreach.
        """
    ),
    FaqEntry(
      id: "why-no-reply",
      category: "coaches",
      question: "Why hasn't this coach replied?",
      answer: """
        There can be many reasons, and we can't tell which one applies. Contact rules may be one: in Division I, \
        the NCAA sets the first date coaches can write back, based on your grade and sport, and nobody can reply \
        during a recruiting shutdown. Check the school's page to see what coaches can do right now. A polite \
        follow-up with something new, like your schedule or a recent result, is always OK.
        """
    ),
    FaqEntry(
      id: "task-locked",
      category: "timeline",
      question: "Why is a task locked?",
      answer: """
        Some tasks depend on earlier ones finishing first, to keep your recruiting progression logical. \
        Complete the dependency and the lock clears automatically.
        """
    ),
    FaqEntry(
      id: "share-document",
      category: "tracking",
      question: "Why can't a school see a document I uploaded?",
      answer: """
        Uploading a document doesn't share it automatically — you choose which schools can see it. Open the \
        document and add the school under sharing.
        """
    ),
    FaqEntry(
      id: "analytics-opt-out",
      category: "account",
      question: "Can I turn off analytics?",
      answer: """
        Yes. Turn off Share usage analytics in Settings → Privacy. We stop collecting how you use the app, \
        and it was never used for advertising. Error reports still reach us so we can fix problems. It \
        starts off for athletes under 18. The setting follows your account.
        """
    )
  ]
}
