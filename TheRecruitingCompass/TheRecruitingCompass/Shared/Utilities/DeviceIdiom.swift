import UIKit

/// The one place the navigation shell asks for the device idiom: the system shows a `sidebarAdaptable`
/// sidebar only on iPad, while iPhone (iPhone Duo's regular-width inner display included) keeps the tab bar.
enum DeviceIdiom {
  @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
}
