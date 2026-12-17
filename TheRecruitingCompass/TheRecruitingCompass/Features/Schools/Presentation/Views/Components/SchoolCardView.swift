import SwiftUI

struct SchoolCardView: View {
  let school: School
  let onToggleFavorite: () -> Void
  var onDelete: () -> Void = {}
  /// Row tap. The card body is the Button and star/trash are its siblings: SwiftUI drops taps on Buttons nested in a Button.
  var onOpen: () -> Void = {}
  var overall: OverallPersonalFit? = nil

  @Environment(\.sizeCategory) private var sizeCategory

  var deleteAccessibilityLabel: String { String(localized: "Delete \(school.name)") }

  private var initialsSize: CGFloat {
    sizeCategory.isAccessibilityCategory ? 56 : 48
  }

  private var initialsFont: Font {
    sizeCategory.isAccessibilityCategory ? .brand(.title2, weight: .bold) : .brand(.body, weight: .bold)
  }

  private var actionButtonSpacing: CGFloat { 16 }
  private var actionButtonSize: CGFloat { 44 }

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Button(action: onOpen) { cardContent }
        .buttonStyle(.pressableCard)

      actionButtons
        .padding(.top, 16 + max(0, (initialsSize - actionButtonSize) / 2))
        .padding(.trailing, 16)
    }
    .accessibilityElement(children: .contain)
  }

  @ViewBuilder
  private var cardContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      headerSection
      badgesSection
      contentSection
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.card)
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(Color(uiColor: .separator), lineWidth: 1)
    )
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
    .hoverEffect(.highlight)
  }

  // MARK: - Header

  @ViewBuilder
  private var headerSection: some View {
    HStack(spacing: 12) {
      schoolLogo
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 4) {
        Text(school.name)
          .font(.brand(.headline))
          .foregroundStyle(.primary)

        if let location = school.displayLocation {
          Text(location)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
        }
      }

      Spacer()

      // Keeps the title clear of the star and trash buttons overlaid in `actionButtons`.
      Color.clear
        .frame(width: actionButtonSize * 2 + actionButtonSpacing, height: actionButtonSize)
        .accessibilityHidden(true)
    }
  }

  @ViewBuilder
  private var actionButtons: some View {
    HStack(spacing: actionButtonSpacing) {
      FavoriteStarButton(isFavorite: school.isFavorite, action: onToggleFavorite)
      deleteButton
    }
  }

  @ViewBuilder
  private var deleteButton: some View {
    Button(role: .destructive, action: onDelete) {
      Image(systemName: "trash")
        .font(.brand(.subheadline))
        .foregroundStyle(Color.errorRed)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(deleteAccessibilityLabel)
    .accessibilityHint("Double tap to delete this school")
  }

  @ViewBuilder
  private var schoolLogo: some View {
    if let faviconUrl = school.faviconUrl, let url = URL(string: faviconUrl) {
      AsyncImage(url: url) { phase in
        switch phase {
        case .success(let image):
          image
            .resizable()
            .scaledToFit()
        case .failure, .empty:
          initialsCircle
        @unknown default:
          initialsCircle
        }
      }
      .frame(width: initialsSize, height: initialsSize)
      .clipShape(RoundedRectangle(cornerRadius: 10))
    } else {
      initialsCircle
    }
  }

  @ViewBuilder
  private var initialsCircle: some View {
    Text(school.initials)
      .font(initialsFont)
      .foregroundStyle(.white)
      .frame(width: initialsSize, height: initialsSize)
      .background(Color.Brand.gold600)
      .clipShape(RoundedRectangle(cornerRadius: 10))
  }

  // MARK: - Badges

  @ViewBuilder
  private var badgesSection: some View {
    FlowLayout(spacing: 8) {
      if let division = school.division, let divisionEnum = Division(rawValue: division) {
        BadgeView(text: divisionEnum.displayName, color: divisionEnum.badgeColor)
      }

      if let statusEnum = SchoolStatus(rawValue: school.status) {
        BadgeView(text: statusEnum.displayName, color: statusEnum.badgeColor)
      }

      PersonalFitPill(overall: overall)

      if let size = school.size {
        BadgeView(text: size.displayName, color: .slate)
      }
    }
  }

  // MARK: - Content

  @ViewBuilder
  private var contentSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let conference = school.conference {
        HStack(spacing: 8) {
          Image(systemName: "sportscourt")
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)

          Text(conference)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
        }
        .accessibilityLabel(String(localized: "Conference: \(conference)"))
      }

      if let notes = school.notes, !notes.isEmpty {
        HStack(alignment: .top, spacing: 8) {
          Image(systemName: "note.text")
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)

          Text(notes)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
        .accessibilityLabel(String(localized: "Notes: \(notes)"))
      }
    }
  }
}

#Preview {
  let school = School(
    id: "1",
    userId: "user-1",
    name: "Stanford University",
    location: "Stanford, CA",
    city: "Stanford",
    state: "CA",
    division: "D1",
    conference: "Pac-12",
    ranking: 5,
    isFavorite: true,
    website: nil,
    faviconUrl: nil,
    twitterHandle: nil,
    instagramHandle: nil,
    ncaaId: nil,
    status: "interested",
    statusChangedAt: nil,
    notes: "Great academic program",
    pros: [],
    cons: [],
    offerDetails: nil,
    academicInfo: nil,
    amenities: nil,
    coachingPhilosophy: nil,
    coachingStyle: nil,
    recruitingApproach: nil,
    communicationStyle: nil,
    successMetrics: nil,
    familyUnitId: "family-1",
    createdBy: nil,
    updatedBy: nil,
    createdAt: "2025-01-01T00:00:00Z",
    updatedAt: "2025-01-01T00:00:00Z"
  )

  SchoolCardView(
    school: school,
    onToggleFavorite: {}
  )
  .padding()
}
