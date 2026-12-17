import SwiftUI

struct DocumentCardView: View {
  let document: Document
  let schoolName: String
  let onTap: () -> Void
  let onDelete: () -> Void

  @Environment(\.sizeCategory) private var sizeCategory

  private var iconSize: CGFloat {
    sizeCategory.isAccessibilityCategory ? 48 : 40
  }

  var body: some View {
    Button(action: onTap) {
      VStack(alignment: .leading, spacing: 8) {
        thumbnailSection
        typeBadge
        Text(document.title)
          .font(.brand(.subheadline))
          .fontWeight(.medium)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
          .foregroundStyle(.primary)
        metadataRow
        if document.isShared {
          sharedBadge
        }
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(.secondarySystemGroupedBackground))
      .clipShape(.rect(cornerRadius: 12))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityHint("Opens document details")
  }

  @ViewBuilder
  private var thumbnailSection: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 8)
        .fill(Color(.systemGray5))
        .aspectRatio(16/9, contentMode: .fit)

      Image(systemName: iconName)
        .font(.system(size: iconSize))
        .foregroundStyle(.secondary)
    }
  }

  private var iconName: String {
    switch document.type {
    case .highlightVideo: return "video.fill"
    case .transcript, .resume, .recLetter, .questionnaire: return "doc.fill"
    case .statsSheet: return "tablecells.fill"
    case .coachAttachment: return "paperclip"
    case .other: return "doc.fill"
    }
  }

  @ViewBuilder
  private var typeBadge: some View {
    Label(document.type.label, systemImage: document.typeSystemImage)
      .font(.brand(.caption))
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(Color.accentPrimary.opacity(0.2))
      .foregroundStyle(.primary)
      .clipShape(.rect(cornerRadius: 6))
  }

  @ViewBuilder
  private var metadataRow: some View {
    Text("\(schoolName) • v\(document.version) • \(document.displayDate)")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
      .lineLimit(1)
  }

  @ViewBuilder
  private var sharedBadge: some View {
    Text("Shared: \(document.sharedWithSchools.count)")
      .font(.brand(.caption))
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(Color.successGreen.opacity(0.2))
      .foregroundStyle(Color.successGreen)
      .clipShape(.rect(cornerRadius: 4))
  }

  private var accessibilityLabel: String {
    String(localized: "\(document.title). \(document.type.label). \(document.isShared ? "Shared with \(document.sharedWithSchools.count) schools. " : "")Uploaded \(document.displayDate).")
  }
}
