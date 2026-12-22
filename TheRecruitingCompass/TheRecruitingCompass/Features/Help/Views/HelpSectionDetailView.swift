//
//  HelpSectionDetailView.swift
//  TheRecruitingCompass
//
//  Renders help content for a single section (getting-started, schools, phases, account).
//

import SwiftUI

struct HelpSectionDetailView: View {
  let section: HelpSection

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        Text("Last reviewed: \(HelpFamilyCopy.lastReviewed)")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)

        HelpSectionContent(section: section)

        HelpFeedbackView(page: "/help/\(section.slug)")
      }
      .padding()
      .padding(.bottom, 24)
    }
    .navigationTitle(section.title)
    .navigationBarTitleDisplayMode(.inline)
  }
}

private struct HelpSectionContent: View {
  let section: HelpSection

  var body: some View {
    switch section {
    case .gettingStarted:
      HelpGettingStartedContent()
    case .schools:
      HelpSchoolsContent()
    case .phases:
      HelpPhasesContent()
    case .account:
      HelpAccountContent()
    case .glossary:
      HelpGlossaryContent()
    case .faq:
      HelpFaqContent()
    }
  }
}

// MARK: - Getting Started

private struct HelpGettingStartedContent: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionBlock {
        HelpSectionHeader(title: "What is The Recruiting Compass?")
        Text("The Recruiting Compass is a recruiting management tool built for student athletes and their families. It helps you organize your college search, track schools and coaches, manage the phases of the recruiting process, and stay on top of every interaction along the way.")
          .font(.brand(.subheadline))
          .foregroundStyle(.primary)
        HelpCallout(type: .tip, text: "You're in charge of your recruiting journey. The Recruiting Compass keeps everything organized so you can focus on making the right connections.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Creating your profile")
        Text("Your athlete profile is the foundation of everything in the app. Complete it before adding schools or coaches.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Navigate to Settings", bodyText: "From the dashboard, go to Settings → Athlete Profile.")
        HelpStepCard(
          step: 2,
          title: "Fill in your details",
          bodyText: "Enter your name, graduation year, sport, position(s), GPA, and test scores. "
            + "Your SAT or ACT score powers academic fit at each school, "
            + "and your GPA tailors the divisions in your school suggestions."
        )
        HelpStepCard(step: 3, title: "Save your profile", bodyText: "Tap Save changes. Your profile is now visible to coaches who view your recruiting page.", isLast: true)
      }

      sectionBlock {
        HelpSectionHeader(title: "Adding family members")
        Text(HelpFamilyCopy.addingFamilyIntro)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpCallout(type: .info, text: HelpFamilyCopy.gettingStartedCallout)
        HelpStepCard(step: 1, title: "Go to Family settings", bodyText: "Navigate to Settings → Family.")
        HelpStepCard(
          step: 2, title: "Invite a family member", bodyText: HelpFamilyCopy.inviteFamilyMemberStep, isLast: true
        )
        HelpCallout(type: .info, text: "Family members can view and edit your athlete profile, school list, and interactions — everyone in the family works together.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Your dashboard")
        Text(FirstRunCopy.helpDashboard)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Text(FirstRunCopy.helpAwaySummary)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpCallout(type: .info, text: FirstRunCopy.helpPace)
      }

      sectionBlock {
        HelpSectionHeader(title: "Understanding the dashboard")
        Text("The dashboard gives you a snapshot of your recruiting progress at a glance.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpImageSlot(caption: "The main dashboard showing your school list, school year, and recent activity.")
        bulletList(items: [
          ("Next up", "your setup steps, reminders and grade tasks in one list, most important first"),
          ("School year", "your year, freshman through senior. It sets which steps you see"),
          ("School list", "your saved schools with fit signals and interaction counts"),
          ("Recent activity", "latest interactions and notifications")
        ])
      }

      sectionBlock {
        HelpSectionHeader(title: "Your first school")
        Text(FirstRunCopy.helpFirstSchool)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      sectionBlock {
        HelpSectionHeader(title: "Signing up before your athlete")
        Text(FirstRunCopy.helpParentBeforeAthlete)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Text(FirstRunCopy.helpViewingAthlete)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      sectionBlock {
        HelpSectionHeader(title: "Your first action")
        Text("Once your profile is set up, the most impactful first step is building your school list.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Search for schools", bodyText: "Go to Search and filter by division, sport, location, or size. Add any school that interests you.", isLast: true)
        HelpCallout(type: .tip, text: "Start broad — you can always narrow your list later. Adding 20–30 schools gives the fit signal calculations enough data to show meaningful patterns.")
      }
    }
  }
}

// MARK: - Schools & Coaches

private struct HelpSchoolsContent: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionBlock {
        HelpSectionHeader(title: "Adding a school to your list")
        Text("Your school list is the core of your recruiting compass. Add every school you're considering, even ones you're unsure about — fit signals will help you prioritize.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Go to Search", bodyText: "Navigate to Search and use the filters to find schools by division, sport, state, or enrollment size.")
        HelpStepCard(step: 2, title: "View the school profile", bodyText: "Tap any school to see its full profile — academic info, athletic program details, and location.")
        HelpStepCard(step: 3, title: "Add to your list", bodyText: "Tap Add to list. The school now appears on your Schools page with initial fit signals.", isLast: true)
      }

      sectionBlock {
        HelpSectionHeader(title: "What are fit signals?")
        Text("Fit signals show how well a school matches your athlete profile across specific dimensions. Each signal appears as a colored pill — Strong, Good, Fair, or Limited — so you can see strengths and gaps at a glance.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpImageSlot(caption: "Fit signals showing Personal Fit and Academic Fit dimensions for a school.")
        Text("Personal Fit evaluates three dimensions:")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        bulletList(items: [
          ("Location fit", "proximity to home and region preference"),
          ("Campus size fit", "enrollment size preference match"),
          ("Cost fit", "tuition and financial aid alignment with your budget")
        ])
        Text("Academic Fit evaluates your academic profile:")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        bulletList(items: [
          ("Academic fit", "your SAT or ACT score vs. the school's typical admitted-student range")
        ])
        HelpCallout(type: .info, text: "Fit signals update automatically when you update your athlete profile. Keep your profile current for the most accurate signals.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Managing your school list", badge: .required)
        Text("Your school list drives everything else in the app — phases, interactions, and recommendation letters are all tied to specific schools.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        bulletList(items: [
          ("Sort", "by recent activity or date added"),
          ("Filter", "by division, state, or interaction status"),
          ("Remove", "tap the school and select Remove from list. This also removes associated interactions.")
        ])
        HelpCallout(type: .warning, text: "Removing a school permanently deletes all coach interactions and notes tied to that school. Archive instead of removing if you want to keep the history.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Logging a coach interaction")
        Text("Every time you communicate with a coach — email, call, campus visit — log it as an interaction. This creates a timeline of your recruiting relationship with each school.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Open a school", bodyText: "Go to your Schools page and tap the school you interacted with.")
        HelpStepCard(step: 2, title: "Select a coach", bodyText: "Tap a coach on the school's page, or tap Add coach if they're not listed yet.")
        HelpStepCard(step: 3, title: "Log the interaction", bodyText: "Tap Log interaction, choose the type, set the date, and add any notes. Tap Save.", isLast: true)
      }

      sectionBlock {
        HelpSectionHeader(title: "Interaction types")
        Text("Choose the type that best describes how contact was made.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        interactionTypeRow(icon: "envelope", title: "Email", detail: "written correspondence with a coach")
        interactionTypeRow(icon: "phone", title: "Phone call", detail: "direct conversation by phone")
        interactionTypeRow(icon: "building.2", title: "Campus visit", detail: "official or unofficial campus visit")
        interactionTypeRow(icon: "bubble.left", title: "Social media", detail: "DMs, follows, or replies on social platforms")
        interactionTypeRow(icon: "doc", title: "Other", detail: "anything that doesn't fit the above")
        HelpCallout(type: .tip, text: "Log interactions on the same day they happen. Notes are easier to write while the details are fresh.")
      }
    }
  }
}

// MARK: - Phases & Letters

private struct HelpPhasesContent: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionBlock {
        HelpSectionHeader(title: "How your plan works")
        Text("Each school year has its own steps. Next up on your dashboard shows what to do now, and Timeline shows all four years.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpCallout(type: .tip, text: "Want the short version again? Tap your school year next to Next up.")
      }

      sectionBlock {
        HelpSectionHeader(title: "What each year is for")
        yearCard(title: "Freshman", text: "The awareness year. Focus on building your athlete profile, exploring what divisions and programs exist, and adding initial schools to your list. NCAA contact rules are restrictive at this stage — coaches generally can't reach out to you yet.")
        yearCard(title: "Sophomore", text: "The research year. Refine your school list, attend camps and showcases to get exposure, and begin logging early interactions. Start identifying target coaches at schools you're serious about.")
        yearCard(title: "Junior", text: "The active year. This is when most serious recruiting communication happens. Coaches can now initiate contact. Log every interaction, request recommendation letters, and begin scheduling official campus visits. NCAA signing periods begin in your junior year for some sports.")
        yearCard(title: "Senior", text: "The decision year. Narrow your list to schools that have extended offers or strong interest. Finalize rec letters, make official visits, and track deadlines. National Signing Day typically falls in your senior year.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Moving to the next year")
        Text("Your year comes from your graduation year and moves up by itself every July 1. There's nothing to press, and unfinished tasks don't hold you back.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpCallout(type: .tip, text: "Wrong year? Check your graduation year in Settings → Player details.")
      }

      sectionBlock {
        HelpSectionHeader(title: "What your pace means")
        Text("Pace comes from three things: the tasks you've finished this year, how recently you've talked with coaches, and how many of your schools you've contacted. It shows up once you've added a coach and logged a conversation, always with one thing you can do about it.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        paceRow(.gettingStarted, "You're new here, or there isn't enough logged yet to say more.")
        paceRow(.onTrack, "Your tasks and coach conversations are up to date.")
        paceRow(.slightlyBehind, "Mostly there. One or two things need attention.")
        paceRow(.atRisk, "Pick one thing and start there. It adds up quickly.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Requesting a recommendation letter")
        Text("Recommendation letters from coaches, teachers, or counselors strengthen your recruiting profile. Track all your requests in one place.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Go to Documents", bodyText: "Navigate to Documents and select the Recommendation Letters tab.")
        HelpStepCard(step: 2, title: "Add a new request", bodyText: "Tap Request letter and enter the recommender's name, relationship, and the school or program the letter is for.")
        HelpStepCard(step: 3, title: "Set a deadline", bodyText: "Add the submission deadline so you receive a reminder before it's due.", isLast: true)
        HelpCallout(type: .tip, text: "Ask for recommendation letters at least 4–6 weeks before the deadline. Give your recommenders plenty of context about the school and what makes you a strong candidate.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Tracking letter status")
        Text("Each letter request moves through these states:")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        letterStatusRow(label: "Requested", color: .orange, text: "You've submitted the request. Waiting for the recommender to confirm.")
        letterStatusRow(
          label: "In progress", color: Color.accentPrimary,
          text: "The recommender has confirmed they'll write it."
        )
        letterStatusRow(
          label: "Received", color: Color.successGreen,
          text: "The letter has been submitted to the school or delivered to you.")
      }
    }
  }
}

// MARK: - Account & Settings

private struct HelpAccountContent: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionBlock {
        HelpSectionHeader(title: "Updating your athlete profile")
        Text("Keep your profile current — fit signals and recommendations update automatically when your profile changes.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Open Settings", bodyText: "Navigate to Settings and select Athlete Profile.")
        HelpStepCard(step: 2, title: "Edit your details", bodyText: "Update any field — graduation year, sport, positions, GPA, SAT/ACT, height, or weight.")
        HelpStepCard(step: 3, title: "Save changes", bodyText: "Tap Save changes. Fit signals for all your schools will update within a few seconds.", isLast: true)
      }

      sectionBlock {
        HelpSectionHeader(title: "Managing family members")
        Text("Family members (parents, guardians) can view your recruiting profile and help keep it up to date.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        HelpStepCard(step: 1, title: "Go to Family settings", bodyText: "Navigate to Settings → Family.")
        HelpStepCard(step: 2, title: "Invite a member", bodyText: HelpFamilyCopy.inviteMemberStep)
        HelpStepCard(step: 3, title: "Manage access", bodyText: "To remove a family member, tap the three-dot menu next to their name and select Remove.", isLast: true)
        HelpCallout(type: .info, text: "A family member's account is linked to your athlete profile — they can view and edit profile information alongside the athlete.")
      }

      sectionBlock {
        HelpSectionHeader(title: HelpFamilyCopy.sectionTitle)
        Text(HelpFamilyCopy.everyAccountIntro)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        bulletList(items: [
          ("Created for you", HelpFamilyCopy.createdForYou),
          ("Invited? You join instead", HelpFamilyCopy.invitedJoin),
          ("Removed, or your family was deleted?", HelpFamilyCopy.removedOrDeleted)
        ])
        Text(HelpFamilyCopy.missingFamilyIntro)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        bulletList(lines: [HelpFamilyCopy.stillLoading, HelpFamilyCopy.loadFailed, HelpFamilyCopy.noFamilyYet])
      }

      sectionBlock {
        HelpSectionHeader(title: "Notification preferences")
        Text("Control which notifications you receive and how you receive them.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Text("Go to Settings → Notifications to enable or disable notifications by category.")
          .font(.brand(.subheadline))
          .foregroundStyle(.primary)
        HelpCallout(type: .tip, text: "Keep Rec letter updates notifications enabled — these are time-sensitive.")
      }

      sectionBlock {
        HelpSectionHeader(title: "Understanding notification types")
        VStack(alignment: .leading, spacing: 12) {
          notificationPriorityRow(title: "High priority", items: [
            "Recommendation letter deadline reminders (7 days out)",
            "New family member invitation"
          ])
          notificationPriorityRow(title: "Medium priority", items: [
            "Interaction logged by a family member",
            "Recommendation letter status change"
          ])
          notificationPriorityRow(title: "Low priority", items: [
            "Weekly recruiting activity summary",
            "School list milestone (e.g., 10 schools added)"
          ])
        }
      }

      sectionBlock {
        HelpSectionHeader(title: "Changing your password")
        HelpStepCard(
          step: 1, title: "Go to User Settings", bodyText: "Navigate to More → Settings → User Settings."
        )
        HelpStepCard(step: 2, title: "Tap Change password", bodyText: "Enter your current password, then your new password twice to confirm.")
        HelpStepCard(step: 3, title: "Save", bodyText: "Tap Update password. You'll be asked to log in again with your new credentials.", isLast: true)
      }

      sectionBlock {
        HelpSectionHeader(title: "Data and privacy")
        Text("Your data is stored securely and never shared with third parties or college programs without your consent. The Recruiting Compass does not sell user data.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        bulletList(items: [
          ("What we store", "your athlete profile, school list, coach interactions, and app activity"),
          ("Who can see it", "only you and family members you've invited"),
          (
            "To delete your account",
            "go to More → Settings → User Settings → Data & Privacy → Request Account Deletion. "
              + "Your account and data are permanently deleted after 30 days; you can cancel any time before then."
          )
        ])
        HelpCallout(type: .important, text: "Account deletion is permanent and cannot be undone. Export your data before deleting if you want to keep a record of your recruiting history.")
      }
    }
  }
}

// MARK: - Glossary

private struct HelpGlossaryContent: View {
  private var groupedTerms: [(letter: String, terms: [GlossaryTerm])] {
    let groups = Dictionary(grouping: GlossaryTerms.all) { String($0.term.prefix(1)).uppercased() }
    return groups.keys.sorted().map { letter in (letter, groups[letter] ?? []) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      ForEach(groupedTerms, id: \.letter) { group in
        VStack(alignment: .leading, spacing: 10) {
          Text(group.letter)
            .font(.brand(.caption))
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .textCase(.uppercase)

          ForEach(group.terms) { entry in
            VStack(alignment: .leading, spacing: 2) {
              Text(entry.term)
                .font(.brand(.subheadline))
                .fontWeight(.medium)
                .foregroundStyle(.primary)
              Text(entry.definition)
                .font(.brand(.subheadline))
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(String(localized: "\(entry.term): \(entry.definition)"))
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
}

// MARK: - FAQ

private struct HelpFaqContent: View {
  @State private var expandedId: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(FaqEntries.all) { entry in
        Divider().opacity(entry.id == FaqEntries.all.first?.id ? 0 : 1)

        Button {
          withAnimation(.easeInOut(duration: 0.2)) {
            expandedId = expandedId == entry.id ? nil : entry.id
          }
        } label: {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(entry.question)
              .font(.brand(.subheadline))
              .fontWeight(.medium)
              .foregroundStyle(.primary)
              .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: expandedId == entry.id ? "chevron.up" : "chevron.down")
              .symbolSwap(on: expandedId == entry.id, bounce: false)
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
          .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "\(entry.question)"))
        .accessibilityHint(expandedId == entry.id ? "Collapses the answer" : "Expands the answer")

        if expandedId == entry.id {
          Text(entry.answer)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .padding(.bottom, 12)
            .accessibilityLabel(String(localized: "\(entry.answer)"))
        }
      }
    }
  }
}

// MARK: - Shared content helpers

@ViewBuilder
private func sectionBlock<Content: View>(@ViewBuilder content: () -> Content) -> some View {
  VStack(alignment: .leading, spacing: 12) {
    content()
  }
  .frame(maxWidth: .infinity, alignment: .leading)
}

private func bulletList(items: [(String, String)]) -> some View {
  bulletList(lines: items.map { "\($0.0) — \($0.1)" })
}

private func bulletList(lines: [String]) -> some View {
  VStack(alignment: .leading, spacing: 8) {
    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
      HelpBulletRow(line: line)
    }
  }
}

/// Internal (not private) so tests can evaluate `body`; ForEach's content closure is unreachable by reflection.
struct HelpBulletRow: View {
  let line: String

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Text("•")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
      Text(verbatim: line)
        .font(.brand(.subheadline))
        .foregroundStyle(.primary)
    }
  }
}

private func interactionTypeRow(icon: String, title: String, detail: String) -> some View {
  HStack(alignment: .top, spacing: 12) {
    Image(systemName: icon)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
      .frame(width: 20, alignment: .center)
    Text("\(title) — \(detail)")
      .font(.brand(.subheadline))
      .foregroundStyle(.primary)
  }
}

private func yearCard(title: LocalizedStringKey, text: LocalizedStringKey) -> some View {
  VStack(alignment: .leading, spacing: 8) {
    Text(title)
      .font(.brand(.headline))
      .foregroundStyle(.primary)
    Text(text)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
  }
  .padding(16)
  .frame(maxWidth: .infinity, alignment: .leading)
  .background(Color(.secondarySystemBackground))
  .clipShape(RoundedRectangle(cornerRadius: 12))
}

private func paceRow(_ label: StatusLabel, _ meaning: LocalizedStringKey) -> some View {
  VStack(alignment: .leading, spacing: 2) {
    Text(label.displayText ?? "")
      .font(.brand(.subheadline, weight: .semibold))
    Text(meaning)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
  }
  .accessibilityElement(children: .combine)
}

private func letterStatusRow(label: LocalizedStringKey, color: Color, text: LocalizedStringKey) -> some View {
  HStack(alignment: .top, spacing: 12) {
    Text(label)
      .font(.brand(.caption))
      .fontWeight(.medium)
      .foregroundStyle(color)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(color.opacity(0.2))
      .clipShape(Capsule())
    Text(text)
      .font(.brand(.subheadline))
      .foregroundStyle(.secondary)
  }
}

private func notificationPriorityRow(title: LocalizedStringKey, items: [String]) -> some View {
  VStack(alignment: .leading, spacing: 4) {
    Text(title)
      .font(.brand(.subheadline))
      .fontWeight(.semibold)
      .foregroundStyle(.primary)
    ForEach(items, id: \.self) { item in
      Text("• \(item)")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
    }
  }
}

#Preview("Getting Started") {
  NavigationStack {
    HelpSectionDetailView(section: .gettingStarted)
  }
}

#Preview("Schools") {
  NavigationStack {
    HelpSectionDetailView(section: .schools)
  }
}
