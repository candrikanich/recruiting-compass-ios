//
//  SelectedCollegeCard.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11
//  Phase 2: Selected college confirmation card
//

import SwiftUI

struct SelectedCollegeCard: View {
  let college: CollegeSearchResult
  let isEnrichmentLoading: Bool
  let onClear: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      // Checkmark icon
      Image(systemName: "checkmark.circle.fill")
        .font(.brand(.title2))
        .foregroundStyle(Color.successGreen)
        .accessibilityHidden(true)

      // College info
      VStack(alignment: .leading, spacing: 4) {
        Text("Selected: \(college.name)")
          .font(.brand(.headline))
          .foregroundStyle(.primary)

        Text(college.location)
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)

        if isEnrichmentLoading {
          HStack(spacing: 8) {
            ProgressView()
              .progressViewStyle(.circular)
              .scaleEffect(0.8)
              .accessibilityLabel(String(localized: "Loading college data"))

            Text("Fetching college data...")
              .font(.brand(.caption))
              .foregroundStyle(Color.accentPrimary)
          }
        } else {
          HStack(spacing: 4) {
            Image(systemName: "checkmark.circle.fill")
              .font(.brand(.caption))
              .foregroundStyle(Color.successGreen)
              .accessibilityHidden(true)

            Text("College data and map coordinates loaded")
              .font(.brand(.caption))
              .foregroundStyle(Color.successGreen)
          }
        }
      }

      Spacer()

      // Clear button
      Button {
        onClear()
      } label: {
        Image(systemName: "xmark.circle.fill")
          .font(.brand(.title3))
          .foregroundStyle(Color.iconGray)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Clear selection"))
      .accessibilityHint("Remove selected college and clear auto-filled fields")
    }
    .padding()
    .background(Color.successGreen.opacity(0.1))
    .clipShape(.rect(cornerRadius: 8))
    .overlay(
      RoundedRectangle(cornerRadius: 8)
        .stroke(Color.successGreen, lineWidth: 1)
    )
    .accessibilityElement(children: .contain)
    .accessibilityLabel(String(localized: "Selected college: \(college.name), \(college.location)"))
  }
}

// MARK: - Preview

#Preview("Loading", traits: .sizeThatFitsLayout) {
  SelectedCollegeCard(
    college: CollegeSearchResult(
      id: "1",
      name: "University of Florida",
      city: "Gainesville",
      state: "FL",
      website: "https://ufl.edu"
    ),
    isEnrichmentLoading: true,
    onClear: { }
  )
  .padding()
}

#Preview("Loaded", traits: .sizeThatFitsLayout) {
  SelectedCollegeCard(
    college: CollegeSearchResult(
      id: "1",
      name: "University of Florida",
      city: "Gainesville",
      state: "FL",
      website: "https://ufl.edu"
    ),
    isEnrichmentLoading: false,
    onClear: { }
  )
  .padding()
}
