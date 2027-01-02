import SwiftUI

/// Left-rail identity + quick-action sections for coach detail on regular width
/// (avatar/name/school, direct channels, notes, tags, profile meta), matching web's
/// coach-page left rail. Stacks above the main content on compact width via
/// `AdaptiveDetailLayout`.
struct CoachDetailRail: View {
  let coach: Coach
  @Bindable var viewModel: CoachDetailViewModel
  let onEdit: () -> Void
  let onDelete: () -> Void
  let onEmail: () -> Void
  let onText: () -> Void
  let onCall: () -> Void
  let onTwitter: () -> Void
  let onInstagram: () -> Void
  let onLog: () -> Void
  var recruitsMyArea = false
  var onToggleArea: (() -> Void)?

  var body: some View {
  VStack(alignment: .leading, spacing: 16) {
    identitySection
    recordSection
  }
  }

  /// Who this coach is + how to reach them — belongs at the top of the page
  /// regardless of layout, so callers stacking sections manually (compact
  /// width) can pull it out separately from `recordSection`.
  @ViewBuilder var identitySection: some View {
    SectionCard {
    CoachDetailHeader(
      coach: coach, school: viewModel.school, onEdit: onEdit, onDelete: onDelete, onEmail: onEmail,
      recruitsMyArea: recruitsMyArea, onToggleArea: onToggleArea
    )
    }

    SectionCard(label: "Direct channels") {
    CoachDirectChannelsGrid(
      coach: coach,
      onEmail: onEmail,
      onText: onText,
      onCall: onCall,
      onTwitter: onTwitter,
      onInstagram: onInstagram,
      onLog: onLog
    )
    }
  }

  /// Low-priority record-keeping (notes/tags/meta) — trails after the
  /// activity history in compact layouts.
  @ViewBuilder var recordSection: some View {
    SectionCard(label: "Internal notes") {
    NotesSection(
      title: String(localized: "Shared notes"),
      notes: $viewModel.editedSharedNotes,
      onBlur: { await viewModel.saveSharedNotes() }
    )
    }

    SectionCard(label: "Tags") {
    CoachTagsCard(
      tags: coach.tags,
      onAdd: { tag in Task { await viewModel.saveTags(coach.tags + [tag]) } },
      onRemove: { tag in Task { await viewModel.saveTags(coach.tags.filter { $0 != tag }) } }
    )
    }

    SectionCard(label: "Profile meta") { CoachProfileMetaCard(coach: coach) }
  }
}
