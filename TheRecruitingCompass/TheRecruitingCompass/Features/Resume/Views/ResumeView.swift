import QuickLook
import SwiftUI

/// Preview, contact choices and activities for the athlete's resume. Mirrors web `pages/settings/resume.vue`.
struct ResumeView: View {
  @State private var viewModel: ResumeViewModel
  @State private var layout: ResumePDF.Layout?
  @State private var exported: ExportedProfilePDF?
  @State private var fullSize: URL?
  @State private var exportFailed = false
  @State private var editing: EditingActivity?
  @State private var editPage: EditPage?

  private struct EditingActivity: Identifiable {
    let id = UUID()
    let index: Int?
    let activity: ProfileActivity
  }

  private enum EditPage: String, Identifiable, CaseIterable {
    case name, basics, academics, athletics, history, metrics, awards
    var id: Self { self }

    var label: String {
      switch self {
      case .name: return String(localized: "Name")
      case .basics: return String(localized: "Graduation year and sport")
      case .metrics: return String(localized: "Metrics")
      case .academics: return String(localized: "School and academics")
      case .athletics: return String(localized: "Position and video")
      case .history: return String(localized: "Teams")
      case .awards: return String(localized: "Awards")
      }
    }
  }

  init(athleteId: String?, isParent: Bool) {
    self.init(viewModel: ResumeViewModel(athleteId: athleteId, isParent: isParent))
  }

  init(viewModel: ResumeViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    Group {
      if viewModel.athleteId == nil {
        ContentUnavailableView(
          "No athlete yet", systemImage: "person.crop.circle.badge.questionmark",
          description: Text("Once your athlete joins your family, you can make their resume here."))
      } else if let resume = viewModel.resume {
        form(resume)
      } else if viewModel.loadFailed {
        ContentUnavailableView {
          Label("Couldn't load the resume", systemImage: "exclamationmark.triangle")
        } actions: {
          Button("Try again") { Task { await viewModel.load() } }.frame(minHeight: 44)
        }
      } else {
        ProgressView("Loading the resume…")
      }
    }
    .navigationTitle("Resume")
    .navigationBarTitleDisplayMode(.inline)
    .writeGated(by: viewModel.writeGate)
    .task { await viewModel.load() }
    .onChange(of: viewModel.resume, initial: true) { _, resume in
      layout = resume.map(ResumePDF.layout)
    }
    .sheet(item: $exported, onDismiss: removeExport) { ActivityShareSheet(activityItems: [$0.url]) }
    .quickLookPreview($fullSize)
    .onChange(of: fullSize) { _, url in if url == nil { removeExport() } }
    .sheet(item: $editing) { item in
      ActivityForm(viewModel: viewModel, index: item.index, activity: item.activity)
    }
    .sheet(item: $editPage, onDismiss: { Task { await viewModel.load() } }, content: editor)
  }

  private func form(_ resume: Resume) -> some View {
    Form {
      if viewModel.loadFailed {
        Section {
          Label("Couldn't refresh this. It may be missing your latest changes.", systemImage: "exclamationmark.triangle")
            .foregroundStyle(Color.errorRed)
          Button("Try again") { Task { await viewModel.load() } }
        }
      }
      if !viewModel.contactOptions.isEmpty {
        Section {
          ForEach(viewModel.contactOptions) { option in
            Toggle(isOn: isChosen(option.key)) { Text(verbatim: option.text) }
              .accessibilityIdentifier("resumeContact-\(option.key.rawValue)")
          }
        } header: {
          Text("Contact details to include")
        } footer: {
          Text("All off until you pick them. Anyone who gets a copy can see them.")
        }
      }
      previewSection(resume)
      if let activities = viewModel.activities { activitiesSection(activities) }
      editSection(resume)
    }
  }

  private func isChosen(_ key: Resume.ContactKey) -> Binding<Bool> {
    Binding(
      get: { viewModel.chosen.contains(key) },
      set: { isOn in
        if isOn { viewModel.chosen.insert(key) } else { viewModel.chosen.remove(key) }
      })
  }

  @ViewBuilder
  private func previewSection(_ resume: Resume) -> some View {
    Section {
      if resume.isEmpty {
        Text("There's nothing to show yet. Start with the athlete profile, and it fills in here.")
      } else if let layout {
        ResumePreview(resume: resume, layout: layout)
          .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
        Button { export(resume) { exported = ExportedProfilePDF(url: $0) } } label: {
          Label("Share or save as PDF", systemImage: "square.and.arrow.up")
        }
        .accessibilityIdentifier("resumeShare")
        Button { export(resume) { fullSize = $0 } } label: {
          Label("View full size", systemImage: "arrow.up.left.and.arrow.down.right")
        }
        if exportFailed {
          Text("Couldn't make the PDF. Try again.").foregroundStyle(Color.errorRed)
        }
      }
    } header: {
      Text("Preview")
    } footer: {
      Text("One page from what's already in the profile. It isn't posted anywhere.")
    }
  }

  private func activitiesSection(_ activities: [ProfileActivity]) -> some View {
    Section {
      ForEach(Array(activities.enumerated()), id: \.offset) { index, activity in
        Button { edit(activity, at: index) } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: activity.title).foregroundStyle(Color.primary)
            Text([activity.kind.label, activity.detail].filter { !$0.isEmpty }.joined(separator: " · "))
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens it to edit or remove")
      }
      Button("Add an activity") {
        edit(ProfileActivity(kind: .extracurricular, title: "", detail: ""), at: nil)
      }
      .disabled(!viewModel.canAddActivity)
      .accessibilityIdentifier("resumeAddActivity")
    } header: {
      Text("Activities and service")
    } footer: {
      Text("Clubs, jobs, volunteering. These only show on the resume.")
    }
  }

  private func edit(_ activity: ProfileActivity, at index: Int?) {
    guard !viewModel.writeGate.blocksWrite() else { return }
    viewModel.clearSaveError()
    editing = EditingActivity(index: index, activity: activity)
  }

  private func editSection(_ resume: Resume) -> some View {
    Section {
      // The name belongs to the athlete's own account, so a parent can't change it.
      ForEach(EditPage.allCases.filter { !(viewModel.isParent && $0 == .name) }) { page in
        Button(page.label) { editPage = page }
      }
    } header: {
      Text("Change the rest")
    } footer: {
      VStack(alignment: .leading, spacing: 8) {
        if !resume.unsourcedMetrics.isEmpty {
          Text("""
            Left off until you say where they came from: \(resume.unsourcedMetrics.joined(separator: ", ")). \
            "Self-reported" is fine.
            """)
            .accessibilityIdentifier("resumeUnsourced")
        }
        if !resume.shortened.isEmpty {
          Text("Only the first \(Resume.maxRows) fit on one page for: \(resume.shortened.joined(separator: ", ")).")
        }
      }
    }
  }

  @ViewBuilder
  private func editor(_ page: EditPage) -> some View {
    switch page {
    case .name: ProfilePageSheet(page: .name)
    case .basics: ProfilePageSheet(page: .basics)
    case .academics: ProfilePageSheet(page: .academics)
    case .athletics: ProfilePageSheet(page: .athletics)
    case .history: PlayerDetailsSheet(initialTab: .history)
    case .awards: PlayerDetailsSheet(initialTab: .publicProfile)
    case .metrics:
      NavigationStack {
        PerformanceDashboardView()
          .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { editPage = nil } }
          }
      }
    }
  }

  private func export(_ resume: Resume, then show: (URL) -> Void) {
    exportFailed = false
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent(PublicProfilePDFRenderer.filename(for: resume.name, kind: "Resume"))
    do {
      guard let data = ResumePDF.render(resume) else { throw CocoaError(.fileWriteUnknown) }
      try data.write(to: url)
      lastExport = url
      show(url)
    } catch {
      exportFailed = true
    }
  }

  /// The file can hold a minor's contact details, so it doesn't stay behind.
  @State private var lastExport: URL?
  private func removeExport() {
    if let lastExport { try? FileManager.default.removeItem(at: lastExport) }
    lastExport = nil
  }
}

/// The page scaled down to the width it's given.
struct ResumePreview: View {
  let resume: Resume
  let layout: ResumePDF.Layout

  var body: some View {
    Color.clear
      .aspectRatio(ResumePage.size, contentMode: .fit)
      .overlay {
        GeometryReader { proxy in
          ResumeSheet(resume: resume, layout: layout)
            .scaleEffect(proxy.size.width / ResumePage.size.width, anchor: .topLeading)
        }
      }
      .clipped()
      .overlay(Rectangle().strokeBorder(Color(uiColor: .separator)))
      .accessibilityElement(children: .contain)
      .accessibilityLabel("Resume preview")
      .accessibilityIdentifier("resumePreview")
  }
}

/// One activity: add it, change it or remove it.
private struct ActivityForm: View {
  let viewModel: ResumeViewModel
  let index: Int?
  @State var activity: ProfileActivity
  @State private var isMissingTitle = false
  @FocusState private var isTitleFocused: Bool
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Picker("Type", selection: $activity.kind) {
          ForEach(ProfileActivity.Kind.allCases, id: \.self) { Text($0.label) }
        }
        Section {
          TextField("What is it?", text: $activity.title, prompt: Text("e.g. Student council"))
            .focused($isTitleFocused)
            .accessibilityIdentifier("resumeActivityTitle")
        } header: {
          Text("What is it?")
        } footer: {
          if isMissingTitle { Text("Say what it is first.").foregroundStyle(Color.errorRed) }
        }
        Section("Your role, or how long (optional)") {
          TextField(
            "Your role, or how long (optional)", text: $activity.detail, prompt: Text("e.g. Class treasurer, 2 years"))
            .accessibilityIdentifier("resumeActivityDetail")
        }
        if let error = viewModel.saveError {
          Text(error).foregroundStyle(Color.errorRed).accessibilityIdentifier("resumeActivityError")
        }
        if let index {
          Button("Remove", role: .destructive) {
            Task { if await viewModel.removeActivity(at: index) { dismiss() } }
          }
          .disabled(viewModel.isSaving)
        }
      }
      .textInputAutocapitalization(.sentences)
      .onChange(of: activity) { _, new in
        activity.title = ProfileActivity.limited(new.title)
        activity.detail = ProfileActivity.limited(new.detail)
        if !new.title.isEmpty { isMissingTitle = false }
      }
      .navigationTitle(index == nil ? "Add an activity" : "Edit activity")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }.disabled(viewModel.isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(viewModel.isSaving ? "Saving…" : "Save", action: save).disabled(viewModel.isSaving)
        }
      }
      .interactiveDismissDisabled(viewModel.isSaving)
    }
  }

  private func save() {
    guard !viewModel.isSaving else { return }
    guard !activity.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      isMissingTitle = true
      isTitleFocused = true
      return
    }
    Task { if await viewModel.save(activity, at: index) { dismiss() } }
  }
}
