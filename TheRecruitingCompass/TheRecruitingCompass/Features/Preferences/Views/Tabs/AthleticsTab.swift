import SwiftUI

struct AthleticsTab: View {
    @Bindable var viewModel: PlayerDetailsViewModel
    @FocusState private var focusedField: String?

    /// Text fields in on-screen order — services and the PBR state row are sport-dependent.
    private var fieldOrder: [String] {
        let services = RecruitingServices.servicesForSport(viewModel.details.primarySport)
        var ids = ["weight", "ncaaId"] + services.map(\.key)
        if services.contains(where: { $0.linkKind == .prepBaseball }) {
            ids.append("prepBaseballState")
        }
        return ids
    }

    private func advanceFocus(from fieldID: String) {
        guard let index = fieldOrder.firstIndex(of: fieldID) else {
            focusedField = nil
            return
        }
        let nextIndex = index + 1
        focusedField = nextIndex < fieldOrder.count ? fieldOrder[nextIndex] : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                cardSection(String(localized: "Physical profile")) {
                    physicalStatsCard
                }

                if !applicableAttributes.isEmpty {
                    cardSection(sportSectionTitle) {
                        attributesCard
                    }
                }

                cardSection(String(localized: "Positions you play")) {
                    PositionChipsView(
                        sport: viewModel.details.primarySport,
                        selectedPositions: Binding(
                            get: { viewModel.details.positions ?? [] },
                            set: {
                                viewModel.details.positions = $0.isEmpty ? nil : $0
                                viewModel.markChanged()
                            }
                        ),
                        isDisabled: viewModel.isReadOnly
                    )
                    .padding()
                }

                if let positions = viewModel.details.positions, !positions.isEmpty {
                    cardSection(String(localized: "Position priority")) {
                        positionPriorityCard(positions)
                    }
                }

                cardSection(String(localized: "Recruiting database IDs")) {
                    externalIdsCard
                }

                cardSection(String(localized: "Video links")) {
                    videoLinksRow
                }
            }
            .padding()
        }
        .background(Color(.secondarySystemBackground))
        .keyboardFieldNavigation(focusedField: $focusedField, order: fieldOrder)
    }

    // MARK: - Physical Stats Card

    @ViewBuilder
    private var physicalStatsCard: some View {
        VStack(spacing: 0) {
            heightRow
            divider
            weightRow
        }
    }

    // MARK: - Attributes Card (registry-driven, per sport)

    /// Section title keyed to the athlete's primary sport (e.g. "Baseball"),
    /// falling back to a sport-agnostic label if none is set.
    private var sportSectionTitle: String {
        guard let sport = viewModel.details.primarySport, !sport.isEmpty else {
            return String(localized: "Attributes")
        }
        return sport.capitalized
    }

    /// Attributes for the athlete's sport, minus any whose position gate excludes
    /// the athlete's primary position (e.g. Ice Hockey "Catches" for non-Goalies).
    private var applicableAttributes: [AthleteAttributes.AttributeDef] {
        let primaryPosition = viewModel.details.primaryPosition
        return AthleteAttributes.attributes(for: viewModel.details.primarySport).filter { attr in
            attr.positions.isEmpty || (primaryPosition.map { attr.positions.contains($0) } ?? false)
        }
    }

    @ViewBuilder
    private var attributesCard: some View {
        let attributes = applicableAttributes
        VStack(spacing: 0) {
            ForEach(Array(attributes.enumerated()), id: \.element.key) { index, attr in
                choiceRow(
                    attr.label,
                    options: attr.options.map { (value: $0, label: attr.optionLabels[$0] ?? $0) },
                    selection: Binding(
                        get: { viewModel.details[attributeKey: attr.key] },
                        set: {
                            viewModel.details[attributeKey: attr.key] = $0
                            viewModel.markChanged()
                        }
                    )
                )
                if index < attributes.count - 1 { divider }
            }
        }
    }

    @ViewBuilder
    private var heightRow: some View {
        HStack {
            Text("Height").font(.brand(.body))
            Spacer()
            Picker(
                "Feet",
                selection: Binding(
                    get: { viewModel.heightFeet },
                    set: { viewModel.updateHeight(feet: $0, inches: viewModel.heightInchesRemainder) }
                )
            ) {
                ForEach(4...7, id: \.self) { ft in
                    Text("\(ft) ft").tag(ft)
                }
            }
            .pickerStyle(.wheel)
            .frame(width: 80, height: 80)
            .clipped()

            Picker(
                "Inches",
                selection: Binding(
                    get: { viewModel.heightInchesRemainder },
                    set: { viewModel.updateHeight(feet: viewModel.heightFeet, inches: $0) }
                )
            ) {
                ForEach(0...11, id: \.self) { i in
                    Text("\(i) in").tag(i)
                }
            }
            .pickerStyle(.wheel)
            .frame(width: 80, height: 80)
            .clipped()
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var weightRow: some View {
        HStack {
            Text("Weight (lbs)").font(.brand(.body))
            Spacer()
            TextField("Weight", value: Binding(
                get: { viewModel.details.weightLbs },
                set: {
                    viewModel.details.weightLbs = $0
                    viewModel.markChanged()
                }
            ), format: .number)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .disabled(viewModel.isReadOnly)
            .focused($focusedField, equals: "weight")
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    // MARK: - Video Links

    /// Row pushing the shared Video Links editor. The editor owns its own toolbar
    /// "Add" button, so it must be pushed rather than embedded inline.
    @ViewBuilder
    private var videoLinksRow: some View {
        NavigationLink {
            VideoLinksEditorView(
                athleteUserId: viewModel.athleteUserId,
                familyUnitId: FamilyManager.shared.currentMember?.familyUnitId,
                isReadOnly: viewModel.isReadOnly
            )
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Video links")
                        .font(.brand(.body))
                        .foregroundStyle(.primary)
                    Text("Hudl, YouTube, or Vimeo highlight reels. \(VideoLink.lengthTip)")
                        .font(.brand(.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.brand(.footnote, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - External IDs Card

    @ViewBuilder
    private var externalIdsCard: some View {
        let services = RecruitingServices.servicesForSport(viewModel.details.primarySport)
        VStack(spacing: 0) {
            // NCAA Eligibility Center — always shown; not a registry recruiting service.
            textRow(String(localized: "NCAA ID"), keyPath: \.ncaaId, fieldID: "ncaaId")
            helperLink(String(localized: "Register at NCAA Eligibility Center"), "https://web3.ncaa.org/ecwr3/")
            ForEach(services, id: \.key) { service in
                divider
                serviceRow(service)
            }
        }
    }

    /// One registry-driven recruiting-service row: an input bound to the flat
    /// `data[key]` field plus a "Get your profile" signup link.
    @ViewBuilder
    private func serviceRow(_ service: RecruitingServices.ServiceDef) -> some View {
        HStack {
            Text(service.label).font(.brand(.body))
            Spacer()
            TextField(service.placeholder, text: Binding(
                get: { viewModel.details[attributeKey: service.key] ?? "" },
                set: {
                    viewModel.details[attributeKey: service.key] = $0.isEmpty ? nil : $0
                    viewModel.markChanged()
                }
            ))
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .keyboardType(service.valueKind == .url ? .URL : .default)
            .textInputAutocapitalization(.never)
            .disabled(viewModel.isReadOnly)
            .submitLabel(service.key == fieldOrder.last ? .done : .next)
            .focused($focusedField, equals: service.key)
            .onSubmit { advanceFocus(from: service.key) }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        helperLink(String(localized: "Get your profile"), service.signupUrl)
        if service.linkKind == .prepBaseball {
            prepBaseballExtras(service)
        }
    }

    /// PBR-specific editor rows: a state input (PBR files profiles by state) and,
    /// once state + the athlete's name resolve, the slug-based profile link.
    @ViewBuilder
    private func prepBaseballExtras(_ service: RecruitingServices.ServiceDef) -> some View {
        divider
        HStack {
            Text("PBR state").font(.brand(.body))
            Spacer()
            TextField(String(localized: "State (e.g. OH)"), text: Binding(
                get: { viewModel.details.prepBaseballState ?? "" },
                set: {
                    viewModel.details.prepBaseballState = $0.isEmpty ? nil : $0
                    viewModel.markChanged()
                }
            ))
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .textInputAutocapitalization(.characters)
            .disabled(viewModel.isReadOnly)
            .submitLabel("prepBaseballState" == fieldOrder.last ? .done : .next)
            .focused($focusedField, equals: "prepBaseballState")
            .onSubmit { advanceFocus(from: "prepBaseballState") }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        if let urlString = RecruitingServices.profileURL(
            for: service,
            value: viewModel.details[attributeKey: service.key],
            state: viewModel.details.prepBaseballState,
            name: viewModel.athleteName
        ), let url = URL(string: urlString) {
            Link(destination: url) {
                HStack(spacing: 4) {
                    Text("View profile")
                    Image(systemName: "arrow.up.right.square")
                }
                .font(.brand(.caption))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private func helperLink(_ title: String, _ urlString: String) -> some View {
        if let url = URL(string: urlString) {
            Link(destination: url) {
                HStack(spacing: 4) {
                    Text(title)
                    Image(systemName: "arrow.up.right.square")
                }
                .font(.brand(.caption))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Position Priority

    /// Selected positions in priority order — index 0 = primary, 1 = secondary.
    /// This ordering is what coach outreach, the recruiting packet, and the
    /// public profile display, so athletes control it explicitly here.
    @ViewBuilder
    private func positionPriorityCard(_ positions: [String]) -> some View {
        VStack(spacing: 0) {
            Text("Order matters — your first pick is what coaches see (they recruit for specific positions).")
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.top, 12)
                .padding(.bottom, 4)
            ForEach(Array(positions.enumerated()), id: \.element) { index, pos in
                positionPriorityRow(index: index, pos: pos, count: positions.count)
                if index < positions.count - 1 { divider }
            }
        }
    }

    private func positionPriorityRow(index: Int, pos: String, count: Int) -> some View {
        HStack(spacing: 12) {
            priorityBadge(index)
            Text(pos).font(.brand(.body))
            Text(CanonicalPositions.abbreviation(sport: viewModel.details.primarySport, pos))
                .font(.brand(.caption).monospaced())
                .foregroundStyle(.tertiary)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button {
                    viewModel.movePosition(index, .up)
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.plainTapTarget)
                .disabled(index == 0 || viewModel.isReadOnly)
                .accessibilityLabel(String(localized: "Move \(pos) up"))
                Button {
                    viewModel.movePosition(index, .down)
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.plainTapTarget)
                .disabled(index == count - 1 || viewModel.isReadOnly)
                .accessibilityLabel(String(localized: "Move \(pos) down"))
            }
            // Lines the arrows up with the card's edge, and leaves long position names room on a small phone.
            .padding(.trailing, -12)
        }
        .font(.brand(.footnote, weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func priorityBadge(_ index: Int) -> some View {
        switch index {
        case 0:
            badgeLabel(String(localized: "PRIMARY"), background: Color.accentColor, foreground: .white)
        case 1:
            badgeLabel(String(localized: "SECONDARY"), background: Color(.tertiarySystemFill), foreground: .primary)
        default:
            Text("\(index + 1)")
                .font(.brand(.caption, weight: .bold))
                .foregroundStyle(.tertiary)
                .frame(width: 28)
        }
    }

    private func badgeLabel(_ text: String, background: Color, foreground: Color) -> some View {
        Text(text)
            .font(.brand(.caption2, weight: .bold))
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background)
            .foregroundStyle(foreground)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    // MARK: - Row Helpers

    private func textRow(_ label: String, keyPath: WritableKeyPath<PlayerDetails, String?>, fieldID: String) -> some View {
        HStack {
            Text(label).font(.brand(.body))
            Spacer()
            TextField(label, text: Binding(
                get: { viewModel.details[keyPath: keyPath] ?? "" },
                set: {
                    viewModel.details[keyPath: keyPath] = $0.isEmpty ? nil : $0
                    viewModel.markChanged()
                }
            ))
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .disabled(viewModel.isReadOnly)
            .submitLabel(fieldID == fieldOrder.last ? .done : .next)
            .focused($focusedField, equals: fieldID)
            .onSubmit { advanceFocus(from: fieldID) }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    /// Web-parity segmented selector: selected option gets a filled accent highlight
    /// (the system `.segmented` style rendered selection too subtly to read).
    private func choiceRow(
        _ label: String,
        options: [(value: String, label: String)],
        selection: Binding<String?>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.brand(.subheadline))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(options, id: \.value) { opt in
                    let isSelected = selection.wrappedValue == opt.value
                    Button {
                        selection.wrappedValue = opt.value
                    } label: {
                        Text(opt.label)
                            .font(.brand(.subheadline, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSelected ? Color.accentColor : Color(.tertiarySystemFill))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isReadOnly)
                    .accessibilityLabel("\(label): \(opt.label)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    // MARK: - Card Section Helper

    private func cardSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.brand(.footnote))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.bottom, 6)
            content()
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    @ViewBuilder
    private var divider: some View { Divider().padding(.leading) }
}

#Preview {
    NavigationStack {
        AthleticsTab(viewModel: PlayerDetailsViewModel(
            preferenceService: PreferencePreviewMock(defaultValue: PlayerDetails.default),
            userRole: .player
        ))
    }
}
