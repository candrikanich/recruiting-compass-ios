import SwiftUI

struct HomeLocationView: View {
  @State private var viewModel: HomeLocationViewModel
  @FocusState private var focusedField: String?
  /// Set when presented as a sheet. Waits for a pending save, so whoever reloads on close sees the change.
  private let onDone: (() -> Void)?

  init(preferenceService: PreferenceManaging, targetUserId: String? = nil, onDone: (() -> Void)? = nil) {
    self.onDone = onDone
    _viewModel = State(initialValue: HomeLocationViewModel(
      preferenceService: preferenceService, targetUserId: targetUserId))
  }

  var body: some View {
    @Bindable var viewModel = viewModel
    Form {
      // Address Section
      Section {
        Button {
          Task { await viewModel.useCurrentLocation() }
        } label: {
          HStack {
            Image(systemName: "location.fill")
            Text("Use my location")
            if viewModel.isRequestingLocation {
              Spacer()
              ProgressView()
            }
          }
        }
        .disabled(viewModel.isRequestingLocation)
        .accessibilityLabel(String(localized: "Use current location"))
        .accessibilityHint("Fills in your address using your current GPS location")

        LabeledContent("Street address") {
          TextField("Street address", text: $viewModel.address, prompt: Text(""))
            .textContentType(.streetAddressLine1)
            .autocapitalization(.words)
            .submitLabel(.next)
            .focused($focusedField, equals: "address")
            .onSubmit { focusedField = "city" }
            .accessibilityLabel(String(localized: "Street address"))
            .multilineTextAlignment(.trailing)
        }

        HStack(spacing: 12) {
          TextField("City", text: $viewModel.city)
            .textContentType(.addressCity)
            .autocapitalization(.words)
            .submitLabel(.next)
            .focused($focusedField, equals: "city")
            .onSubmit { focusedField = "state" }
            .accessibilityLabel(String(localized: "City"))

          TextField("State", text: $viewModel.state)
            .textContentType(.addressState)
            .autocapitalization(.allCharacters)
            .frame(width: 60)
            .submitLabel(.next)
            .focused($focusedField, equals: "state")
            .onSubmit { focusedField = "zip" }
            .accessibilityLabel(String(localized: "State (2 letters)"))
            .accessibilityHint("Enter 2-letter state code")
        }

        LabeledContent("ZIP code") {
          TextField("ZIP code", text: $viewModel.zip, prompt: Text(""))
            .textContentType(.postalCode)
            .keyboardType(.numberPad)
            .focused($focusedField, equals: "zip")
            .accessibilityLabel(String(localized: "ZIP code"))
            .multilineTextAlignment(.trailing)
        }
      } header: {
        Text("Address")
      } footer: {
        Text("Your home location is used to calculate distances to schools. Changes save automatically.")
          .font(.brand(.caption))
      }

      // Coordinates Section
      Section {
        Button {
          Task {
            await viewModel.geocodeAddress()
          }
        } label: {
          HStack {
            Image(systemName: "mappin.and.ellipse")
            Text("Lookup from address")
            if viewModel.isGeocoding {
              Spacer()
              ProgressView()
            }
          }
        }
        .disabled(!viewModel.hasValidAddress || viewModel.isGeocoding)
        .accessibilityLabel(String(localized: "Lookup coordinates from address"))
        .accessibilityHint(viewModel.hasValidAddress ? "Tap to geocode address" : "Enter city and state first")

        if viewModel.hasCoordinates {
          HStack {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(Color.successGreen)
            VStack(alignment: .leading, spacing: 4) {
              Text("Coordinates ready")
                .font(.brand(.subheadline))
                .fontWeight(.medium)
              Text(viewModel.coordinatesText)
                .font(.brand(.caption))
                .foregroundStyle(.secondary)
            }
          }
          .accessibilityElement(children: .combine)
          .accessibilityLabel(String(localized: "Coordinates ready: \(viewModel.coordinatesText)"))
        }

        if let latitude = viewModel.location.latitude, let longitude = viewModel.location.longitude {
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text("Latitude:")
                .foregroundStyle(.secondary)
              Spacer()
              Text(latitude, format: .number.precision(.fractionLength(6)))
                .fontWeight(.medium)
            }

            HStack {
              Text("Longitude:")
                .foregroundStyle(.secondary)
              Spacer()
              Text(longitude, format: .number.precision(.fractionLength(6)))
                .fontWeight(.medium)
            }
          }
          .font(.brand(.subheadline))
          .accessibilityElement(children: .combine)
          .accessibilityLabel(
            String(
              localized: """
                Latitude \(latitude.formatted(.number.precision(.fractionLength(6)))), \
                longitude \(longitude.formatted(.number.precision(.fractionLength(6))))
                """
            )
          )
        }
      } header: {
        Text("Coordinates")
      } footer: {
        Text("Coordinates are automatically calculated from your address for distance calculations.")
          .font(.brand(.caption))
      }
    }
    .navigationTitle("Home location")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        SaveStatusView(status: viewModel.saveStatus)
      }
      if let onDone {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done", action: onDone)
            .disabled(viewModel.isSaving)
        }
      }
    }
    .interactiveDismissDisabled(onDone != nil && viewModel.isSaving)
    .overlay {
      PreferenceLoadingOverlay(
        isLoading: viewModel.isLoading,
        message: String(localized: "Loading location...")
      )
    }
    .preferenceErrorAlert(errorMessage: $viewModel.errorMessage)
    .keyboardFieldNavigation(focusedField: $focusedField, order: ["address", "city", "state", "zip"])
    .sensoryFeedback(.success, trigger: viewModel.hapticSuccessTrigger)
    .task {
      await viewModel.loadLocation()
    }
  }

}

#Preview {
  let location = HomeLocation(
    address: "123 Main St",
    city: "Springfield",
    state: "IL",
    zip: "62701",
    latitude: 39.7817,
    longitude: -89.6501
  )

  // Simple preview mock
  final class PreviewMock: PreferenceManaging {
    let location: HomeLocation
    init(location: HomeLocation) { self.location = location }
    func fetchPreferences<T: Codable>(category: PreferenceCategory, userId: String?) async throws -> T? {
      return location as? T
    }
    func savePreferences<T: Codable>(category: PreferenceCategory, userId: String?, data: T) async throws -> T { data }
    func deletePreferences(category: PreferenceCategory) async throws {}
  }

  return NavigationStack {
    HomeLocationView(preferenceService: PreviewMock(location: location))
  }
}
