#if DEBUG
import SwiftUI

/// Debug-only launch target (`--motion-gallery`): the motion components on one backend-free screen so UI tests
/// and screenshots can drive them. Compiled out of Release.
struct MotionGalleryApp: App {
  var body: some Scene {
    WindowGroup { MotionGalleryView() }
  }
}

struct MotionGalleryView: View {
  @State private var period = SubscriptionProduct.Period.annual
  @State private var removals = 0
  @State private var uploadProgress: Double?
  @State private var isUploading = false
  @State private var isListLoading = true
  @State private var showsRowConfirm = true

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 28) {
        SlidingSegmentedControl(
          label: String(localized: "Billing period"),
          options: [
            .init(value: SubscriptionProduct.Period.annual, title: String(localized: "Yearly")),
            .init(value: SubscriptionProduct.Period.monthly, title: String(localized: "Monthly"))
          ],
          selection: $period
        )
        .accessibilityIdentifier("gallery-period")
        Text(period == .annual ? "yearly-selected" : "monthly-selected")
          .accessibilityIdentifier("gallery-period-state")

        HoldToConfirmButton(
          title: String(localized: "Hold to delete 12 schools"),
          completedTitle: String(localized: "12 schools deleted"),
          confirmationTitle: String(localized: "Delete 12 schools?"),
          confirmationButtonTitle: String(localized: "Delete"),
          onConfirm: { removals += 1 }
        )
        .accessibilityIdentifier("gallery-hold")
        Text("removals: \(removals)").accessibilityIdentifier("gallery-removals")

        AsyncButton(
          title: "Upload transcript",
          loadingTitle: "Uploading",
          isLoading: isUploading,
          progress: uploadProgress,
          successTitle: "Uploaded",
          expandsHorizontally: false,
          action: runUpload
        )
        .accessibilityIdentifier("gallery-upload")

        // Same shape as ProfileView's deletion step: hold button and Cancel side by side in a List row.
        List {
          if showsRowConfirm {
            HStack(spacing: 12) {
              HoldToConfirmButton(
                title: String(localized: "Hold to delete"),
                completedTitle: String(localized: "Deleted"),
                confirmationTitle: String(localized: "Delete?"),
                confirmationButtonTitle: String(localized: "Delete"),
                onConfirm: {}
              )
              .accessibilityIdentifier("gallery-row-hold")
              Button("Cancel") { showsRowConfirm = false }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("gallery-row-cancel")
            }
          }
        }
        .frame(height: 110)

        Button("Reload list") { isListLoading = true; finishLoadingSoon() }
          .accessibilityIdentifier("gallery-reload")
        SkeletonReveal(isLoading: isListLoading) {
          SkeletonListView(label: String(localized: "Loading coaches"), rowCount: 3)
        } content: {
          Text("Coaches loaded").frame(maxWidth: .infinity, minHeight: 120)
            .accessibilityIdentifier("gallery-revealed")
        }
        .frame(minHeight: 180)
      }
      .padding()
    }
    .task { finishLoadingSoon() }
  }

  private func finishLoadingSoon() {
    Task {
      try? await Task.sleep(for: .seconds(1))
      isListLoading = false
    }
  }

  private func runUpload() {
    isUploading = true
    uploadProgress = 0
    Task {
      for step in 1...10 {
        try? await Task.sleep(for: .milliseconds(150))
        uploadProgress = Double(step) / 10
      }
      isUploading = false
    }
  }
}
#endif
