import SwiftUI

/// Tracks who was asked for a letter, and when it's due. No NavigationStack of its own: it is pushed inside one.
struct RecommendationLettersView: View {
  @State private var viewModel: RecommendationLettersViewModel

  init(viewModel: RecommendationLettersViewModel? = nil) {
    _viewModel = State(initialValue: viewModel ?? RecommendationLettersViewModel())
  }

  var body: some View {
    SkeletonReveal(isLoading: viewModel.showsSkeleton) {
      SkeletonListView(label: String(localized: "Loading recommendation letters"))
    } content: {
      content
    }
    .navigationTitle("Recommendation letters")
    .navigationBarTitleDisplayMode(.inline)
    .writeGated(by: viewModel.writeGate)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          viewModel.add()
        } label: {
          Image(systemName: "plus")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(viewModel.owner == nil)
        .accessibilityLabel(String(localized: "Request letter"))
        .accessibilityIdentifier("add_letter_button")
      }
    }
    .task(id: viewModel.owner?.familyUnitId) { await viewModel.load() }
    .refreshable { await viewModel.refresh() }
    .sheet(item: $viewModel.form) { form in
      RecommendationLetterForm(letter: form.letter) { await viewModel.save($0, in: form) }
    }
    .confirmationDialog(
      "Delete recommendation letter?", isPresented: isPresented($viewModel.letterToDelete), titleVisibility: .visible,
      presenting: viewModel.letterToDelete
    ) { letter in
      Button("Delete letter", role: .destructive) { Task { await viewModel.delete(letter) } }
      Button("Cancel", role: .cancel) {}
    } message: { letter in
      Text("Delete the letter from \(letter.writerName)? This can't be undone.")
    }
    .alert("Couldn't delete", isPresented: isPresented($viewModel.deleteError), presenting: viewModel.deleteError) { _ in
      Button("Got it", role: .cancel) {}
    } message: { Text($0) }
  }

  private func isPresented<Item>(_ item: Binding<Item?>) -> Binding<Bool> {
    Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
  }

  @ViewBuilder
  private var content: some View {
    if viewModel.letters.isEmpty {
      ScrollView {
        if viewModel.loadFailed {
          InlineErrorView(message: Self.loadError, onRetry: retry)
        } else {
          EmptyStateView(
            icon: "envelope.open",
            title: String(localized: "No recommendation letters yet"),
            message: String(localized: "Letters from coaches and teachers strengthen your recruiting profile"),
            actionTitle: String(localized: "Request letter"),
            actionHint: String(localized: "Opens the form to add a letter")
          ) { viewModel.add() }
        }
      }
      .defaultScrollAnchor(.center)
    } else {
      list
    }
  }

  private static let loadError = String(localized: "Couldn't load your recommendation letters.")

  private func retry() { Task { await viewModel.load() } }

  @ViewBuilder
  private var list: some View {
    List {
      if viewModel.loadFailed {
        Section {
          Text(Self.loadError).foregroundStyle(Color.errorRed)
          Button("Retry", action: retry)
        }
      }
      Section {
        Picker("Status", selection: $viewModel.statusFilter) {
          Text("All statuses").tag(LetterStatus?.none)
          ForEach(LetterStatus.selectableCases) { Text($0.displayName).tag(LetterStatus?.some($0)) }
        }
        Picker("Deadline", selection: $viewModel.deadlineFilter) {
          Text("All").tag(LetterDeadline?.none)
          ForEach(LetterDeadline.allCases) { Text($0.displayName).tag(LetterDeadline?.some($0)) }
        }
        if viewModel.isFiltering {
          Button("Clear filters") { viewModel.clearFilters() }
        }
      }
      Section {
        if viewModel.visibleLetters.isEmpty {
          Text("No letters match your filters").foregroundStyle(Color.secondaryText)
        }
        ForEach(viewModel.visibleLetters) { letter in
          Button { viewModel.edit(letter) } label: { RecommendationLetterRow(letter: letter) }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "Opens the letter to edit"))
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
              // Not role .destructive: that removes the row before the confirmation is answered.
              Button("Delete", systemImage: "trash") { viewModel.requestDelete(letter) }.tint(Color.errorRed)
            }
        }
      }
    }
    .listStyle(.insetGrouped)
  }
}
