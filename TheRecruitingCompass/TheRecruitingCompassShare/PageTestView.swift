import Observation
import SwiftUI
import UIKit

@Observable
@MainActor
final class PageTestModel {
  enum State {
    case loading
    case loaded(CapturedPage)
    case failed
  }

  var state: State = .loading
}

struct PageTestView: View {
  let model: PageTestModel
  let onDone: () -> Void
  @State private var didCopy = false

  var body: some View {
    NavigationStack {
      content
        .navigationTitle("TRC page test")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Done", action: onDone)
          }
        }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch model.state {
    case .loading:
      ProgressView("Reading page")
    case .failed:
      ContentUnavailableView("Nothing readable was shared", systemImage: "exclamationmark.triangle")
    case .loaded(let page):
      List {
        Section {
          Button(didCopy ? "Copied" : "Copy report", systemImage: didCopy ? "checkmark" : "doc.on.doc") {
            UIPasteboard.general.string = page.report
            didCopy = true
          }
        }
        Section("Page") {
          LabeledContent("Page content", value: page.hasPageContent ? "Yes" : "No, link only")
          LabeledContent("Characters", value: "\(page.text.count)")
          LabeledContent("Embedded frames", value: "\(page.frameCount)")
          Text(page.title.isEmpty ? "No title" : page.title)
          Text(page.url).font(.caption)
        }
        textSection("Headings", page.headings)
        textSection("Lines with dates", page.dateLines)
        textSection("Lines with prices", page.costLines)
        Section("First text") {
          Text(String(page.text.prefix(3000))).font(.caption)
        }
      }
    }
  }

  private func textSection(_ title: String, _ rows: [String]) -> some View {
    Section(title) {
      if rows.isEmpty {
        Text("None found").foregroundStyle(.secondary)
      }
      ForEach(Array(rows.enumerated()), id: \.offset) { row in
        Text(row.element)
      }
    }
  }
}
