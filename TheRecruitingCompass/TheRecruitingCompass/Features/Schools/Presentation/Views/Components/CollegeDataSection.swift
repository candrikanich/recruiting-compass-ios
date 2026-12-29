import SwiftUI

struct CollegeDataSection: View {
  let school: School
  let isLookingUp: Bool
  let lookupError: String?
  let onLookup: () async -> Void
  /// NCAA scholarship-limit reference line, computed at the view-model level
  /// from the athlete's sport + this school's division (see
  /// SchoolDetailViewModel.scholarshipLine). Nil hides the row entirely.
  var scholarshipLine: String? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("College data")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)

        Spacer()

        Button {
          Task { await onLookup() }
        } label: {
          if isLookingUp {
            ProgressView()
              .progressViewStyle(.circular)
              .scaleEffect(0.8)
              .accessibilityLabel(String(localized: "Looking up college data"))
          } else {
            Label("Lookup", systemImage: "magnifyingglass")
              .font(.brand(.subheadline))
          }
        }
        .buttonStyle(.tapTarget)
        .disabled(isLookingUp)
        .accessibilityLabel(String(localized: "Lookup college data from College Scorecard"))
      }

      if let error = lookupError {
        HStack(spacing: 8) {
          Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .accessibilityHidden(true)

          Text(error)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
      }

      if let info = school.academicInfo {
        VStack(alignment: .leading, spacing: 10) {
          if let size = info.undergradSize {
            InfoRow(label: "Undergrad size", value: size)
          }

          if let admissionRate = info.admissionRate {
            InfoRow(label: "Admission rate", value: "\(Int(admissionRate * 100))%")
          }

          if let tuitionIn = info.tuitionInState {
            InfoRow(label: "Tuition (in-state)", value: "$\(Int(tuitionIn).formatted())")
          }

          if let tuitionOut = info.tuitionOutOfState {
            InfoRow(label: "Tuition (out-of-state)", value: "$\(Int(tuitionOut).formatted())")
          }

          if let scholarshipLine {
            Text(scholarshipLine)
              .font(.brand(.subheadline, weight: .medium))
              .padding(8)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(Color(.systemGray5))
              .clipShape(.rect(cornerRadius: 6))
          }

          if info.undergradSize == nil && info.admissionRate == nil {
            Text("No college data available. Use 'Lookup' to fetch from College Scorecard.")
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
              .italic()
              .padding(.vertical, 4)
          }
        }
      }
    }
    .padding()
    .background(Color(.systemGray6))
    .clipShape(.rect(cornerRadius: 12))
  }
}

#Preview {
  VStack(spacing: 16) {
    CollegeDataSection(
      school: School(
        id: "1",
        userId: "user1",
        name: "Test University",
        location: "Test, CA",
        city: "Test",
        state: "CA",
        division: "D1",
        conference: "Pac-12",
        ranking: nil,
        isFavorite: false,
        website: nil,
        faviconUrl: nil,
        twitterHandle: nil,
        instagramHandle: nil,
        ncaaId: nil,
        status: "interested",
        statusChangedAt: nil,
        notes: nil,
        pros: [],
        cons: [],
        offerDetails: nil,
        academicInfo: AcademicInfo(
          gpaRequirement: nil,
          satRequirement: nil,
          actRequirement: nil,
          additionalRequirements: nil,
          address: nil,
          city: nil,
          state: nil,
          latitude: nil,
          longitude: nil,
          studentSize: nil,
          baseballFacilityAddress: nil,
          mascot: nil,
          undergradSize: "15000",
          carnegieSize: "L",
          tuitionInState: 12000,
          tuitionOutOfState: 45000,
          admissionRate: 0.23,
          distanceFromHome: nil
        ),
        amenities: nil,
        coachingPhilosophy: nil,
        coachingStyle: nil,
        recruitingApproach: nil,
        communicationStyle: nil,
        successMetrics: nil,
        familyUnitId: "family1",
        createdBy: nil,
        updatedBy: nil,
        createdAt: "2025-01-01T00:00:00Z",
        updatedAt: "2025-01-01T00:00:00Z"
      ),
      isLookingUp: false,
      lookupError: nil,
      onLookup: {}
    )
    .padding()
  }
}
