import SwiftUI

/// Full-screen block shown when this version is below the server's minimum supported version.
struct UpdateRequiredView: View {
  let requiredVersion: AppVersion
  @Environment(\.openURL) private var openURL

  var body: some View {
    ZStack {
      Color.Brand.forest600
        .ignoresSafeArea()

      VStack(spacing: 24) {
        Image(systemName: "arrow.down.app.fill")
          .font(.brand(.largeTitle))
          .imageScale(.large)
          .foregroundStyle(.white)
          .accessibilityHidden(true)

        VStack(spacing: 12) {
          Text("Update required")
            .font(.brand(.title, weight: .bold))
            .foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)

          Text(
            // swiftlint:disable:next line_length
            "This version of The Recruiting Compass is no longer supported. Update to version \(requiredVersion.description) or later to keep using the app — your data is safe and will be waiting for you."
          )
          .font(.brand(.body))
          .foregroundStyle(Color.Brand.forest100)
          .multilineTextAlignment(.leading)
        }

        Button {
          openURL(AppInfo.appStoreURL)
        } label: {
          Text("Update now")
            .font(.brand(.headline))
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.accentFill)
        .accessibilityHint("Opens the App Store")

        Text("You're on version \(AppInfo.displayVersion)")
          .font(.brand(.footnote))
          .foregroundStyle(Color.Brand.forest200)
      }
      .padding(32)
      .frame(maxWidth: 480)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("updateRequiredView")
  }
}

#Preview {
  UpdateRequiredView(requiredVersion: AppVersion(major: 1, minor: 1, patch: 0))
}
