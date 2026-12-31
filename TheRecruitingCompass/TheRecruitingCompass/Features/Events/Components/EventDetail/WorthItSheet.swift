import SwiftUI

/// Opens the "Is it worth it?" questions from a camp or showcase.
struct WorthItSection: View {
  let onOpen: () -> Void

  var body: some View {
    Section {
      Text("An invitation on its own isn't a reason to go. Talk it through before you pay.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
      Button("Go through the questions", action: onOpen)
        .foregroundStyle(Color.accentPrimary)
        .frame(minHeight: 44)
    } header: {
      Text("Is it worth it?")
    }
  }
}

/// Five questions to talk through. No score, and any of them can be skipped. Mirrors web `EventWorthIt.vue`.
struct WorthItSheet: View {
  @State private var viewModel: WorthItViewModel
  @State private var isAskingToDiscard = false
  @Environment(\.dismiss) private var dismiss
  private let onSaved: () -> Void

  init(event: FullEvent, service: (any WorthItManaging)? = nil, onSaved: @escaping () -> Void) {
    self.init(viewModel: WorthItViewModel(event: event, service: service ?? WorthItServiceImpl()), onSaved: onSaved)
  }

  init(viewModel: WorthItViewModel, onSaved: @escaping () -> Void) {
    _viewModel = State(initialValue: viewModel)
    self.onSaved = onSaved
  }

  var body: some View {
    NavigationStack {
      Form { content }
        .navigationTitle("Is it worth it?")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .interactiveDismissDisabled(viewModel.isSaving || viewModel.isChanged)
        .writeGated(by: viewModel.writeGate)
        .task { await viewModel.load() }
        .alert(viewModel.problemTitle, isPresented: $viewModel.isShowingProblem) {
          Button("OK") {}
        } message: {
          Text(verbatim: viewModel.problemMessage)
        }
        .confirmationDialog("Leave without saving?", isPresented: $isAskingToDiscard, titleVisibility: .visible) {
          Button("Leave without saving", role: .destructive) { dismiss() }
          Button("Keep editing", role: .cancel) {}
        }
    }
    .tint(Color.accentPrimary)
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.state {
    case .loading:
      ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Loading your answers")
    case .failed:
      Section {
        Text("Couldn't load your answers. Check your connection and try again.")
          .foregroundStyle(Color.errorRed)
        Button("Try again") { Task { await viewModel.load() } }
          .foregroundStyle(Color.accentPrimary)
          .frame(minHeight: 44)
      }
    case .ready:
      Section {
        Text("Talk these through before you pay. There's no score, and you can skip any question.")
        Text("\(viewModel.saved.count) of \(WorthItQuestion.allCases.count) answered")
          .foregroundStyle(.secondary)
        if viewModel.didFail {
          Text("Couldn't save your answers. What you typed is still here, so try again.")
            .foregroundStyle(Color.errorRed)
        }
      }
      .font(.brand(.subheadline))
      ForEach(WorthItQuestion.allCases, content: section)
    }
  }

  private func section(_ question: WorthItQuestion) -> some View {
    Section {
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: question.question)
          .font(.brand(.body, weight: .medium))
          .fixedSize(horizontal: false, vertical: true)
        Text(verbatim: question.hint)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
      TextField(
        "Your answer",
        text: Binding(get: { viewModel.typed[question] ?? "" }, set: { viewModel.type($0, for: question) }),
        axis: .vertical)
        .lineLimit(2...8)
        .disabled(viewModel.isSaving)
        .accessibilityLabel(question.question)
        .accessibilityHint(question.hint)
        .accessibilityIdentifier("worthIt-\(question.rawValue)")
      if viewModel.conflicts.contains(question) { conflict(question) }
    }
  }

  private func conflict(_ question: WorthItQuestion) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      if let theirs = viewModel.saved[question] {
        Text("Someone in your family just changed this to: \u{201C}\(theirs)\u{201D}")
      } else {
        Text("Someone in your family just cleared this answer.")
      }
      Text("Yours isn't saved yet. Save again to use yours.")
      Button("Use theirs") { viewModel.useTheirs(question) }
        .foregroundStyle(Color.accentPrimary)
        .frame(minHeight: 44)
        .accessibilityLabel("Use theirs: \(question.question)")
    }
    .font(.brand(.subheadline))
    .buttonStyle(.borderless)
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) {
      Button("Close") {
        if viewModel.isChanged { isAskingToDiscard = true } else { dismiss() }
      }
      .disabled(viewModel.isSaving)
    }
    ToolbarItem(placement: .confirmationAction) {
      if viewModel.isSaving {
        ProgressView().accessibilityLabel("Saving your answers")
      } else {
        Button("Save", action: save).disabled(!viewModel.isChanged)
      }
    }
  }

  private func save() {
    Task {
      if await viewModel.save() {
        onSaved()
        dismiss()
      }
    }
  }
}
