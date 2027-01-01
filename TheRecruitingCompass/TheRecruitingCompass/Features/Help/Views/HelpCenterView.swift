//
//  HelpCenterView.swift
//  TheRecruitingCompass
//
//  Help center overview: title + grid of section cards (matches web /help).
//

import SwiftUI

struct HelpCenterView: View {
  // Optional so a screen shown without them (previews, sample-data screens) treats the reader as not a parent.
  @Environment(AuthManager.self) private var authManager: AuthManager?
  @Environment(FamilyManager.self) private var familyManager: FamilyManager?

  private var showsParentPlaybook: Bool {
    ParentPlaybookAccess.isParent(member: familyManager?.currentMember, role: authManager?.user?.role)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        headerView

        LazyVGrid(columns: [
          GridItem(.flexible(), spacing: 16),
          GridItem(.flexible(), spacing: 16)
        ], spacing: 16) {
          ForEach(HelpSection.allCases) { section in
            NavigationLink(value: MorePath.helpSection(slug: section.slug)) {
              HelpOverviewCard(title: section.title, description: section.description, icon: section.icon)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "\(section.title)"))
            .accessibilityHint("Opens \(section.title) help")
          }

          if showsParentPlaybook {
            NavigationLink(value: MorePath.parentPlaybook) {
              HelpOverviewCard(
                title: String(localized: "Parent Playbook"),
                description: String(localized: "Short ideas for supporting your athlete without taking over."),
                icon: "lightbulb")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("help-parent-playbook")
          }
        }
      }
      .padding()
    }
    .navigationTitle("Help center")
    .navigationBarTitleDisplayMode(.inline)
  }

  @ViewBuilder
  private var headerView: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Help center")
        .font(.brand(.title2))
        .bold()
        .foregroundStyle(.primary)

      Text("Everything you need to use The Recruiting Compass.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "Help center. Everything you need to use The Recruiting Compass."))
  }
}

// MARK: - Overview Card
private struct HelpOverviewCard: View {
  let title: String
  let description: String
  let icon: String

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Image(systemName: icon)
        .font(.brand(.title2))
        .foregroundStyle(Color.accentPrimary)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 4) {
        Text(title)
          .font(.brand(.body))
          .fontWeight(.semibold)
          .foregroundStyle(.primary)

        Text(description)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(3)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .stroke(Color(.separator).opacity(0.5), lineWidth: 1)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "\(title): \(description)"))
  }
}

#Preview {
  NavigationStack {
    HelpCenterView()
  }
}
