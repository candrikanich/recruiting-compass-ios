import SwiftUI

struct VideoLinksEditorView: View {
  @State private var viewModel: VideoLinksEditorViewModel
  @State private var isShowingAddSheet = false
  @State private var editingLink: VideoLink?

  var showsAddButton: Bool { !viewModel.isReadOnly }

  init(
    athleteUserId: String,
    familyUnitId: String?,
    isReadOnly: Bool,
    service: any VideoLinksManaging = VideoLinksServiceImpl()
  ) {
    _viewModel = State(initialValue: VideoLinksEditorViewModel(
      service: service, athleteUserId: athleteUserId,
      familyUnitId: familyUnitId, isReadOnly: isReadOnly
    ))
  }

  var body: some View {
    Group {
      if viewModel.isLoading && viewModel.links.isEmpty {
        SkeletonListView(label: String(localized: "Loading video links"))
      } else if viewModel.links.isEmpty {
        emptyState
      } else {
        linksList
      }
    }
    .navigationTitle("Video links")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if showsAddButton {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            openForm(editing: nil)
          } label: {
            Image(systemName: "plus")
          }
          .disabled(!viewModel.canAddLink)
          .accessibilityLabel(String(localized: "Add video link"))
        }
      }
    }
    .writeGated(by: viewModel.writeGate)
    .sheet(isPresented: $isShowingAddSheet) {
      NavigationStack {
        AddEditVideoLinkView(viewModel: viewModel, editingLink: editingLink)
          .errorAlert($viewModel.errorMessage)
      }
    }
    .errorAlert($viewModel.errorMessage, when: !isShowingAddSheet)
    .task {
      await viewModel.load()
    }
  }

  private func openForm(editing link: VideoLink?) {
    guard !viewModel.writeGate.blocksWrite() else { return }
    editingLink = link
    isShowingAddSheet = true
  }

  // MARK: - Empty State

  @ViewBuilder
  private var emptyState: some View {
    EmptyStateView(
      icon: "play.rectangle",
      title: String(localized: "No video links yet"),
      message: String(localized: "Add links to Hudl, YouTube, or Vimeo highlight film for coaches to watch."),
      actionTitle: showsAddButton ? String(localized: "Add your first video link") : nil,
      actionHint: showsAddButton ? String(localized: "Opens the form to add a video link") : nil
    ) {
      openForm(editing: nil)
    }
    .frame(maxHeight: .infinity)
  }

  // MARK: - Links List

  @ViewBuilder
  private var linksList: some View {
    List {
      ForEach(viewModel.links) { link in
        VideoLinkRow(link: link)
          .contentShape(Rectangle())
          .onTapGesture {
            guard !viewModel.isReadOnly else { return }
            openForm(editing: link)
          }
          .swipeActions(edge: .trailing) {
            if !viewModel.isReadOnly {
              Button(role: .destructive) {
                Task { await viewModel.deleteLink(id: link.id) }
              } label: {
                Label("Delete", systemImage: "trash")
              }
            }
          }
      }
    }
  }
}

// MARK: - Video Link Row

private struct VideoLinkRow: View {
  let link: VideoLink

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(link.title.flatMap { $0.isEmpty ? nil : $0 } ?? link.platform.displayName)
          .font(.brand(.body))
          .fontWeight(.medium)

        Text(link.url)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer()

      Label(link.healthStatus.displayName, systemImage: healthIcon)
        .font(.brand(.caption2, weight: .medium))
        .labelStyle(.iconOnly)
        .foregroundStyle(healthColor)
        .accessibilityHidden(false)
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(String(localized: "\(link.title ?? link.platform.displayName): \(link.healthStatus.displayName)"))
  }

  private var healthIcon: String {
    switch link.healthStatus {
    case .healthy: return "checkmark.circle.fill"
    case .broken: return "exclamationmark.triangle.fill"
    case .unknown: return "questionmark.circle"
    }
  }

  private var healthColor: Color {
    switch link.healthStatus {
    case .healthy: return Color.successGreen
    case .broken: return Color.errorRed
    case .unknown: return .secondary
    }
  }
}

#if DEBUG
extension VideoLinksEditorView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: VideoLinksEditorViewModel) {
    self.init(athleteUserId: "", familyUnitId: nil, isReadOnly: viewModel.isReadOnly)
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
