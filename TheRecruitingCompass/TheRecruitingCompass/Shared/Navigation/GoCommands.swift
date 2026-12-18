import SwiftUI

extension FocusedValues {
  /// Published by the root view so menu commands can switch destinations.
  @Entry var selectAppDestination: ((AppDestination) -> Void)?
}

/// The Go menu: ⌘1–⌘4 for the main sections and ⌘, for Settings. Titled commands show up in the
/// iPad keyboard-shortcut overlay and menu bar, which hidden zero-size buttons never did.
struct GoCommands: Commands {
  @FocusedValue(\.selectAppDestination) private var select

  var body: some Commands {
    CommandMenu("Go") {
      ForEach(Array(AppDestination.SidebarSection.main.destinationsIgnoringFlags.enumerated()), id: \.element) { index, destination in
        Button(LocalizedStringKey(destination.label)) { select?(destination) }
          .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
      }
      Divider()
      Button("Notifications") { select?(.notifications) }
      Button("Settings") { select?(.settings) }
        .keyboardShortcut(",", modifiers: .command)
    }
  }
}
