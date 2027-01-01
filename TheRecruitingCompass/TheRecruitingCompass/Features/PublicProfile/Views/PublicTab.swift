import SwiftUI
import UIKit

/// Editor + live-preview container for the "Public Profile" segment of Player Profile.
/// Owns its own `PublicProfileViewModel`, scoped to the shared `PlayerDetailsViewModel`'s
/// athlete context (`targetUserId`/`familyUnitId`), and re-assembles the coach-facing
/// `PublicProfileCard` preview whenever an editor control commits a change.
///
/// Structure mirrors web `ProfileSetup.vue` (Figma parity, PRs #507–509): workspace bar,
/// Share card (custom URL folded in), Appearance, Content, Section Configuration
/// (reorder + eye toggle), Recruitment Status, then a live preview + QR code.
struct PublicTab: View {
    @Environment(EntitlementStore.self) private var entitlementStore: EntitlementStore?
    @State private var vm: PublicProfileViewModel
    @State private var exportedPDF: ExportedProfilePDF?
    @State private var isExporting = false
    @State private var isShowingShareSheet = false
    @State private var isShowingPerformance = false
    @State private var newValueTag = ""
    @State private var newAwardTitle = ""
    @State private var newAwardYear = ""

    private let bioCharacterLimit = 300
    private let lookingForCharacterLimit = 600

    init(viewModel: PlayerDetailsViewModel) {
        self.init(targetUserId: viewModel.publicTargetUserId)
    }

    /// Hosts the editor over a view model the caller built, so tests can drive its state.
    init(profileViewModel: PublicProfileViewModel) {
        _vm = State(initialValue: profileViewModel)
    }

    /// Standalone entry point (Dashboard card, More menu) — reachable without a
    /// `PlayerDetailsViewModel`, scoped to `targetUserId` (nil = current user).
    init(targetUserId: String?) {
        _vm = State(initialValue: PublicProfileViewModel(
            service: PublicProfileServiceImpl(),
            authManager: AuthManager.shared,
            targetUserId: targetUserId,
            familyUnitId: FamilyManager.shared.familyUnitId
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch vm.contentState {
                case .selectAthlete:
                    selectAthleteNotice
                case .unconfigured:
                    unconfiguredNotice
                case .failed(let message):
                    loadFailedNotice(message)
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .accessibilityLabel(String(localized: "Loading public profile"))
                case .editor:
                    workspaceBar
                    AthleticHiddenNote(viewModel: vm)
                    shareCard
                    Group {
                        appearanceCard
                        contentCard
                        sectionConfigCard
                        recruitmentStatusCard
                    }
                    .disabled(vm.isReadOnly)

                    if let saveError = vm.saveError {
                        Text(saveError)
                            .font(.brand(.caption))
                            .foregroundStyle(Color.errorRed)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel(Text(saveError))
                    }

                    livePreview
                }
            }
            .padding()
        }
        .onChange(of: entitlementStore?.isReadOnly ?? false, initial: true) { _, readOnly in
            vm.isReadOnly = readOnly
        }
        .task {
            await vm.load()
            await vm.assembleCard()
            await vm.refreshGuardianStatus()
        }
        .onDisappear {
            let capturedVM = vm
            Task { await capturedVM.flushPendingSaves() }
        }
        .sheet(item: $exportedPDF) { pdf in
            ActivityShareSheet(activityItems: [pdf.url])
        }
        .sheet(isPresented: $isShowingPerformance, onDismiss: reassembleCard) {
            NavigationStack {
                PerformanceDashboardView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { isShowingPerformance = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $isShowingShareSheet) {
            if let shareURL = vm.shareURL {
                ActivityShareSheet(activityItems: [shareURL])
            }
        }
    }

    // MARK: - Workspace bar

    @ViewBuilder
    private var workspaceBar: some View {
        HStack {
            Label(String(localized: "RecruitingCompass Workspace"), systemImage: "viewfinder.circle")
                .font(.brand(.subheadline, weight: .semibold))
            Spacer()
            HStack(spacing: 8) {
                statusPill
                Toggle("", isOn: $vm.isPublished)
                    .labelsHidden()
                    .onChange(of: vm.isPublished) { _, requested in
                        Task {
                            await vm.setPublished(requested)
                            await vm.assembleCard()
                        }
                    }
                    .disabled(vm.isUpdatingPublish || ((vm.isGuardianPending || vm.isReadOnly) && !vm.isPublished))
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(String(localized: "Publish public profile"))
                    .accessibilityIdentifier("publicProfilePublishToggle")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))

        PublishStatusNotes(publishError: vm.publishError, isReadOnly: vm.isReadOnly)

        if vm.isGuardianPending && !vm.isPublished {
            Text("Publishing is locked until your guardian confirms your account.")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var statusPill: some View {
        Text(vm.isPublished
             ? String(localized: "Your profile is live & public")
             : String(localized: "Not published"))
        .font(.brand(.caption, weight: .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(vm.isPublished ? Color.successGreen.opacity(0.15) : Color.Surface.muted)
        .foregroundStyle(vm.isPublished ? Color.successGreen : Color.Text.muted)
        .clipShape(Capsule())
    }

    // MARK: - Share card (custom URL folded in per PR #509)

    @ViewBuilder
    private var shareCard: some View {
        boxedCard(title: String(localized: "Share profile link")) {
            ShareLinkRow(url: vm.shareURL) {
                UIPasteboard.general.string = vm.shareURL?.absoluteString
            }
            Button {
                isShowingShareSheet = true
            } label: {
                Label(String(localized: "Share profile"), systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(vm.shareURL == nil)

            Divider()
            vanitySlugField
        }
    }

    @ViewBuilder
    private var vanitySlugField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Custom URL (optional)"))
                .font(.brand(.subheadline))
            TextField(String(localized: "your-name"), text: $vm.vanitySlug)
                .disabled(vm.isReadOnly)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .onChange(of: vm.vanitySlug) { _, _ in vm.validateSlug() }
                .onSubmit { commit() }
            if let slugError = vm.slugError {
                Text(slugError)
                    .font(.brand(.caption))
                    .foregroundStyle(Color.errorRed)
            }
        }
    }

    // MARK: - 1. Appearance Settings

    @ViewBuilder
    private var appearanceCard: some View {
        boxedCard(title: String(localized: "1. Appearance settings")) {
            Text(String(localized: "Hero background color theme"))
                .font(.brand(.subheadline))
            HeaderColorPicker(selection: $vm.headerColor)
                .onChange(of: vm.headerColor) { _, _ in commit() }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Label(String(localized: "Upload custom banner"), systemImage: "photo")
                    .font(.brand(.footnote, weight: .medium))
                    .foregroundStyle(Color.Text.muted)
                Text(String(localized: "Recommended: 1200×400 JPG or PNG"))
                    .font(.brand(.caption2))
                    .foregroundStyle(Color.Text.muted)
                // Parity note: web doesn't render the banner on the public hero yet
                // either (§7 of the handoff spec) — this control round-trips
                // `banner_url` for when that lands, but has no upload flow yet.
            }
        }
    }

    // MARK: - 2. Profile Content — Bio → Looking For → Values → Awards

    @ViewBuilder
    private var contentCard: some View {
        boxedCard(title: String(localized: "2. Profile content")) {
            bioField
            Divider()
            lookingForField
            Divider()
            valuesTagsEditor
            Divider()
            awardsEditor
        }
    }

    @ViewBuilder
    private var bioField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Bio"))
                .font(.brand(.subheadline))
            TextEditor(text: $vm.bio)
                .frame(minHeight: 100)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.Surface.border, lineWidth: 1))
                .onChange(of: vm.bio) { _, newValue in
                    if newValue.count > bioCharacterLimit {
                        vm.bio = String(newValue.prefix(bioCharacterLimit))
                    }
                    vm.scheduleDebouncedSave(.bio)
                }
            Text("\(vm.bio.count)/\(bioCharacterLimit)")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var lookingForField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "What I'm looking for"))
                .font(.brand(.subheadline))
            TextEditor(text: $vm.lookingFor)
                .frame(minHeight: 80)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.Surface.border, lineWidth: 1))
                .onChange(of: vm.lookingFor) { _, newValue in
                    if newValue.count > lookingForCharacterLimit {
                        vm.lookingFor = String(newValue.prefix(lookingForCharacterLimit))
                    }
                    vm.scheduleDebouncedSave(.lookingFor)
                }
            Text("\(vm.lookingFor.count)/\(lookingForCharacterLimit)")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var valuesTagsEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Values"))
                .font(.brand(.subheadline))
            if !vm.valuesTags.isEmpty {
                FlowChips(chips: vm.valuesTags.map { "\($0)  ×" })
                    // Tap targets: a chip-per-tag remove list, mirroring web's
                    // removable-tag chips without a custom wrapping Layout.
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(vm.valuesTags, id: \.self) { tag in
                        HStack {
                            Text(tag).font(.brand(.footnote))
                            Spacer()
                            Button {
                                vm.removeValueTag(tag)
                                commit()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
                            .buttonStyle(.tapTarget)
                            .accessibilityLabel(String(localized: "Remove \(tag)"))
                        }
                    }
                }
            }
            HStack {
                TextField(String(localized: "Add a value (e.g. Academics, Faith)"), text: $newValueTag)
                    .textFieldStyle(.roundedBorder)
                Button(String(localized: "Add")) {
                    vm.addValueTag(newValueTag)
                    newValueTag = ""
                    commit()
                }
                .disabled(newValueTag.trimmingCharacters(in: .whitespaces).isEmpty || vm.valuesTags.count >= 12)
            }
            Text(String(localized: "\(vm.valuesTags.count)/12"))
                .font(.brand(.caption2))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var awardsEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Awards"))
                .font(.brand(.subheadline))
            ForEach(vm.awards) { award in
                HStack {
                    Text(award.year.map { "\(award.title) · \($0)" } ?? award.title)
                        .font(.brand(.footnote))
                    Spacer()
                    Button {
                        vm.removeAward(award)
                        commit()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.tapTarget)
                    .accessibilityLabel(String(localized: "Remove \(award.title)"))
                }
            }
            HStack {
                TextField(String(localized: "Award title"), text: $newAwardTitle)
                    .textFieldStyle(.roundedBorder)
                TextField(String(localized: "Year"), text: $newAwardYear)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(width: 80)
                Button(String(localized: "Add")) {
                    vm.addAward(title: newAwardTitle, year: Int(newAwardYear))
                    newAwardTitle = ""
                    newAwardYear = ""
                    commit()
                }
                .disabled(newAwardTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - 3. Section Configuration (reorder + eye toggle)

    @ViewBuilder
    private var sectionConfigCard: some View {
        boxedCard(title: String(localized: "3. Section configuration")) {
            VStack(spacing: 8) {
                ForEach(Array(vm.sections.enumerated()), id: \.element.key) { index, section in
                    sectionConfigRow(section, index: index)
                }
                athleticVisibilityRow
            }
        }
    }

    @ViewBuilder
    private var athleticVisibilityRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Athletic details and social links"))
                    .font(.brand(.footnote, weight: .medium))
                Text(String(
                    localized: "Position, height, weight, jersey number, recruiting profiles and social handles."
                ))
                    .font(.brand(.caption))
                    .foregroundStyle(Color.Text.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                vm.showAthletic.toggle()
                commit()
            } label: {
                Image(systemName: vm.showAthletic ? "eye" : "eye.slash")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("athletic-visibility")
            .accessibilityLabel(vm.showAthletic
                ? String(localized: "Hide athletic details and social links")
                : String(localized: "Show athletic details and social links"))
        }
        .padding(10)
        .background(Color.Surface.muted.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func sectionConfigRow(_ section: ProfileSection, index: Int) -> some View {
        HStack {
            VStack(spacing: 2) {
                Button {
                    guard index > 0 else { return }
                    vm.moveSections(fromOffsets: IndexSet(integer: index), toOffset: index - 1)
                    commit()
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.tapTarget)
                .disabled(index == 0)
                Button {
                    guard index < vm.sections.count - 1 else { return }
                    vm.moveSections(fromOffsets: IndexSet(integer: index), toOffset: index + 2)
                    commit()
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.tapTarget)
                .disabled(index == vm.sections.count - 1)
            }
            .font(.brand(.caption))
            .accessibilityLabel(String(localized: "Reorder \(section.key.label)"))

            Text(section.key.label)
                .font(.brand(.footnote))
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                vm.toggleSectionVisibility(section.key)
                commit()
            } label: {
                Image(systemName: section.visible ? "eye" : "eye.slash")
            }
            .buttonStyle(.tapTarget)
            .accessibilityLabel(String(localized: section.visible ? "Hide \(section.key.label)" : "Show \(section.key.label)"))
        }
        .padding(10)
        .background(Color.Surface.muted.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 4. Recruitment Status

    @ViewBuilder
    private var recruitmentStatusCard: some View {
        boxedCard(title: String(localized: "4. Recruitment status")) {
            Picker(String(localized: "Commitment status"), selection: $vm.commitmentStatus) {
                ForEach(CommitmentStatus.selectableCases, id: \.self) { status in
                    Text(status.label).tag(status)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: vm.commitmentStatus) { _, _ in commit() }

            Text(String(localized: "Updating this adds a status tag to your live page"))
                .font(.brand(.caption))
                .foregroundStyle(Color.Text.muted)

            if vm.commitmentStatus == .committed {
                Picker(String(localized: "Committed school"), selection: $vm.committedSchoolId) {
                    Text(String(localized: "Select a school")).tag(String?.none)
                    ForEach(vm.availableSchools) { school in
                        Text(school.name).tag(Optional(school.id))
                    }
                }
                .onChange(of: vm.committedSchoolId) { _, _ in commit() }
            }
        }
    }

    // MARK: - Live Preview

    @ViewBuilder
    private var livePreview: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "What coaches see"))
                .font(.brand(.headline))
            if !vm.leftOffMetrics.isEmpty {
                MetricsLeftOffNote(labels: vm.leftOffMetrics) { isShowingPerformance = true }
            }
            if let card = vm.cardData {
                PublicProfileCard(data: card)
                downloadPDFButton(card: card)
            }
            if let shareURL = vm.shareURL {
                ProfileQRCodeView(url: shareURL)
            }
        }
    }

    @ViewBuilder
    private func downloadPDFButton(card: PublicProfileData) -> some View {
        Button {
            exportPDF(card: card)
        } label: {
            HStack(spacing: 8) {
                if isExporting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.down.doc").accessibilityHidden(true)
                }
                Text(String(localized: "Download as PDF"))
                    .font(.brand(.callout, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .disabled(isExporting)
        .accessibilityLabel(String(localized: "Download profile as PDF"))
        .accessibilityHint(String(localized: "Creates a PDF of your public profile to share"))
    }

    private func exportPDF(card: PublicProfileData) {
        isExporting = true
        Task {
            defer { isExporting = false }
            guard let data = await PublicProfilePDFRenderer.renderWithPhoto(card) else { return }
            let filename = PublicProfilePDFRenderer.filename(for: card.playerName)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
            do {
                try data.write(to: url)
                exportedPDF = ExportedProfilePDF(url: url)
            } catch {
                // Non-fatal: leave the sheet unpresented if the temp write fails.
            }
        }
    }

    @ViewBuilder
    private var selectAthleteNotice: some View {
        Text(String(localized: "Select an athlete to edit their public profile."))
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.Surface.card)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func loadFailedNotice(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Public profile didn't load"))
                .font(.brand(.headline))
            Text(message)
                .font(.brand(.subheadline))
                .foregroundStyle(.secondary)
            Button {
                Task {
                    await vm.load()
                    await vm.assembleCard()
                }
            } label: {
                Label(String(localized: "Retry"), systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var unconfiguredNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Public profile not available"))
                .font(.brand(.headline))
            Text(String(
                localized: "Set up your public profile on the web to share a coach-facing link."
            ))
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func boxedCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.brand(.subheadline, weight: .semibold))
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// A source may have been added on the Performance screen.
    private func reassembleCard() {
        Task { await vm.assembleCard() }
    }

    private func commit() {
        Task {
            await vm.save()
            await vm.assembleCard()
        }
    }
}
