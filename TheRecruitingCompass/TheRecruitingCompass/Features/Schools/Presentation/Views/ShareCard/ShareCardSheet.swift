import SwiftUI

/// Preview of the card with Share and Save to Photos. Nothing leaves the device until the user taps one of them.
struct ShareCardSheet: View {
  @State private var viewModel: ShareCardViewModel
  @Environment(\.dismiss) private var dismiss

  init(viewModel: ShareCardViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 16) {
          preview
          if viewModel.phase == .ready, let image = viewModel.image { actions(image: image) }
          if let message = viewModel.saveMessage {
            Text(message)
              .font(.brand(.footnote))
              .foregroundStyle(.secondary)
              .multilineTextAlignment(.center)
              .accessibilityIdentifier("share-card-save-message")
          }
          Text("Nothing is posted for you. Download it or share it wherever you like.")
            .font(.brand(.footnote))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding()
      }
      .navigationTitle(viewModel.kind.sheetTitle)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close") { dismiss() }
            .frame(minWidth: 44, minHeight: 44)
        }
      }
      .task { await viewModel.load() }
    }
    .presentationDetents([.large])
  }

  @ViewBuilder private var preview: some View {
    switch viewModel.phase {
    case .loading:
      ProgressView("Getting your card ready…")
        .frame(maxWidth: .infinity, minHeight: 240)
    case .failed:
      Text("Couldn't make the card. Close this and try again.")
        .font(.brand(.body))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 240)
    case .ready:
      if let image = viewModel.image {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .clipShape(RoundedRectangle(cornerRadius: 12))
          .accessibilityLabel(accessibilityDescription)
          .accessibilityIdentifier("share-card-preview")
      }
    }
  }

  private var accessibilityDescription: String {
    let card = viewModel.content
    return [card.headline, card.schoolName, card.athleteName, card.details]
      .filter { !$0.isEmpty }
      .joined(separator: ". ")
  }

  private func actions(image: UIImage) -> some View {
    VStack(spacing: 12) {
      ShareLink(
        item: ShareCardPNG(image: image),
        preview: SharePreview(viewModel.kind.sheetTitle, image: Image(uiImage: image))
      ) {
        Label("Share", systemImage: "square.and.arrow.up")
          .font(.brand(.headline))
          .frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.borderedProminent)
      .simultaneousGesture(TapGesture().onEnded { viewModel.trackShareStarted() })
      .accessibilityIdentifier("share-card-share")

      Button {
        Task { await viewModel.saveToPhotos() }
      } label: {
        Label("Save to Photos", systemImage: "square.and.arrow.down")
          .font(.brand(.headline))
          .frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.bordered)
      .disabled(viewModel.saveState == .saving)
      .accessibilityIdentifier("share-card-save")
    }
  }
}
