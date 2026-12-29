import SwiftUI
import Foundation

/// Section displaying school contact & social information with edit capability
struct SchoolBasicInfoDisplaySection: View {
  let school: School
  let onEdit: () -> Void

  private func isPresent(_ value: String?) -> Bool {
    guard let value else { return false }
    return !value.isEmpty
  }

  private var hasContactInfo: Bool {
    isPresent(school.academicInfo?.address)
      || isPresent(school.phone)
      || isPresent(school.website)
      || isPresent(school.athleticsUrl)
      || isPresent(school.mascot)
      || !(school.schoolColors?.isEmpty ?? true)
      || isPresent(school.twitterHandle)
      || isPresent(school.instagramHandle)
  }

  @ViewBuilder
  private func socialRow(label: String, handle: String?, baseURL: String) -> some View {
    if let handle, !handle.isEmpty {
      let stripped = handle.hasPrefix("@") ? String(handle.dropFirst()) : handle
      HStack(alignment: .top) {
        Text("\(label):")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Spacer()
        if let url = URL(string: "\(baseURL)\(stripped)") {
          Link(destination: url) {
            HStack(spacing: 4) {
              Text(handle)
                .font(.brand(.subheadline))
              Image(systemName: "safari")
                .font(.brand(.subheadline))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
          }
        } else {
          Text(handle)
            .font(.brand(.subheadline))
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(String(localized: "\(label): \(handle). Tap to open."))
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Contact & social")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)

        Spacer()

        Button("Edit") {
          onEdit()
        }
        .accessibilityLabel(String(localized: "Edit contact and social"))
      }

      if let address = school.academicInfo?.address, !address.isEmpty {
        InfoRow(label: "Campus address", value: address)
      }

      if let phone = school.phone, !phone.isEmpty {
        HStack(alignment: .top) {
          Text("Phone:")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          Spacer()
          if let url = URL(string: "tel:\(phone.filter { !$0.isWhitespace })") {
            Link(phone, destination: url)
              .font(.brand(.subheadline))
          } else {
            Text(phone)
              .font(.brand(.subheadline))
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Phone: \(phone). Tap to call."))
      }

      socialRow(label: "Twitter", handle: school.twitterHandle, baseURL: "https://twitter.com/")
      socialRow(label: "Instagram", handle: school.instagramHandle, baseURL: "https://instagram.com/")

      if !hasContactInfo {
        Text("No contact info yet. Tap Edit to add a website, socials, or phone.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      if let website = school.website, !website.isEmpty {
        let urlString = (website.hasPrefix("http://") || website.hasPrefix("https://"))
          ? website
          : "https://\(website)"
        HStack(alignment: .top) {
          Text("Website:")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          Spacer()
          if let url = URL(string: urlString) {
            Link(destination: url) {
              HStack(spacing: 4) {
                Text(website)
                  .font(.brand(.subheadline))
                  .multilineTextAlignment(.trailing)
                  .lineLimit(2)
                  .truncationMode(.middle)
                Image(systemName: "safari")
                  .font(.brand(.subheadline))
              }
              .frame(minHeight: 44)
              .contentShape(Rectangle())
            }
          } else {
            Text(website)
              .font(.brand(.subheadline))
              .multilineTextAlignment(.trailing)
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Website: \(website). Tap to open in browser."))
      }

      if let mascot = school.mascot, !mascot.isEmpty {
        InfoRow(label: "Mascot", value: mascot)
      }

      if let colors = school.schoolColors, !colors.isEmpty {
        HStack(alignment: .top) {
          Text("Colors:")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          Spacer()
          HStack(spacing: 6) {
            ForEach(colors, id: \.self) { color in
              Circle()
                .fill(Color(hex: color))
                .frame(width: 16, height: 16)
                .overlay(Circle().stroke(Color.Surface.borderStrong, lineWidth: 1))
            }
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Colors: \(colors.joined(separator: ", "))"))
      }

      if let conferenceUrl = ConferenceUrlLookup.url(for: school.conference), let conference = school.conference {
        HStack(alignment: .top) {
          Text("Conference:")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          Spacer()
          Link(destination: conferenceUrl) {
            HStack(spacing: 4) {
              Text(conference)
                .font(.brand(.subheadline))
              Image(systemName: "safari")
                .font(.brand(.subheadline))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Conference: \(conference). Tap to open in browser."))
      }

      if let athleticsUrl = school.athleticsUrl, !athleticsUrl.isEmpty {
        let urlString = (athleticsUrl.hasPrefix("http://") || athleticsUrl.hasPrefix("https://"))
          ? athleticsUrl
          : "https://\(athleticsUrl)"
        HStack(alignment: .top) {
          Text("Athletics:")
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
          Spacer()
          if let url = URL(string: urlString) {
            Link(destination: url) {
              HStack(spacing: 4) {
                Text(athleticsUrl)
                  .font(.brand(.subheadline))
                  .multilineTextAlignment(.trailing)
                  .lineLimit(2)
                  .truncationMode(.middle)
                Image(systemName: "safari")
                  .font(.brand(.subheadline))
              }
              .frame(minHeight: 44)
              .contentShape(Rectangle())
            }
          } else {
            Text(athleticsUrl)
              .font(.brand(.subheadline))
              .multilineTextAlignment(.trailing)
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Athletics website: \(athleticsUrl). Tap to open in browser."))
      }
    }
    .padding()
    .background(Color(.systemGray6))
    .clipShape(.rect(cornerRadius: 12))
  }
}

#Preview {
  // Preview removed - requires School model with memberwise initializer
  // Use in-app preview or add mock data factory
  VStack {
    Text("SchoolBasicInfoDisplaySection Preview")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
    Text("Add mock school factory for preview")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
  }
  .padding()
}
