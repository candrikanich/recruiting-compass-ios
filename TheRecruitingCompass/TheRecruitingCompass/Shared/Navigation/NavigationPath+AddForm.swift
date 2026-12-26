import SwiftUI

extension NavigationPath {
  /// Swaps the add form on top of the stack for the item it just created, so Back from the new
  /// item's detail returns to wherever the form was opened from instead of to an emptied form.
  mutating func replaceAddForm(with destination: some Hashable) {
    if !isEmpty { removeLast() }
    append(destination)
  }
}
