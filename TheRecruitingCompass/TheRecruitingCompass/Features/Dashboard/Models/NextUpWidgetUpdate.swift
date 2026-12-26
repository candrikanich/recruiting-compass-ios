import Foundation

/// What the dashboard's Next up list means for the Home Screen widget.
enum NextUpWidgetUpdate: Equatable {
  /// Still loading, or something couldn't be read: the last snapshot is better than a partial one.
  case keep
  /// There is nothing true to show, so the widget asks the person to open the app.
  case clear
  case show(step: WidgetSnapshot.Step?, then: String?, viewer: WidgetSnapshot.Viewer)

  /// - Parameters:
  ///   - isShown: false while a parent's athlete hasn't joined and Home shows other steps instead.
  ///   - isSavedCopy: Home shows the device's last copy, which can be days old. Publishing it would date it today.
  ///   - isAccessRefused: the server says this family is off limits, so the last step can't stay on the Home Screen.
  ///   - queuedCount: steps the server still holds back; with an empty list, "all caught up" would be wrong.
  init(
    content: NextUpContent, isShown: Bool, isSavedCopy: Bool, isAccessRefused: Bool, queuedCount: Int,
    isParent: Bool, athleteFullName: String?, schoolName: (String) -> String?
  ) {
    guard isShown, !isAccessRefused else {
      self = .clear
      return
    }
    guard !isSavedCopy, !content.isLoading, !content.hasFailure else {
      self = .keep
      return
    }
    guard !content.items.isEmpty || queuedCount == 0 else {
      self = .clear
      return
    }
    let firstName = athleteFullName?.split(separator: " ").first.map(String.init)
    self = .show(
      step: content.items.first.map { item in
        WidgetSnapshot.Step(
          title: item.title,
          schoolName: item.suggestion?.relatedSchoolId.flatMap(schoolName),
          why: item.why,
          action: item.action,
          link: DeepLinkHandler.url(for: item.destination))
      },
      then: content.items.dropFirst().first?.title,
      viewer: isParent ? .parent(athleteFirstName: firstName) : .player)
  }

  /// Signing out changes the dashboard's content too, and that must not put a step back on the Home Screen.
  func apply(to store: WidgetSnapshotStore, isSignedIn: Bool, now: Date = .now) {
    guard isSignedIn else { return }
    switch self {
    case .keep: break
    case .clear: store.clear()
    case .show(let step, let then, let viewer):
      store.save(.nextUp(.init(step: step, then: then, viewer: viewer, updatedAt: now)))
    }
  }
}
