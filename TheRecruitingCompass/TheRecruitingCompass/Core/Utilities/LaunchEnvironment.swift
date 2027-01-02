import Foundation

/// Launch-time switches that let test runs skip work only a real user session needs.
/// Debug-only: a Release binary always launches as the real app.
enum LaunchEnvironment {
  /// XCTest sets these only in the host app it injects a unit-test bundle into (never in a UI-tested app),
  /// so either one means nobody will drive the UI. Recent Xcode passes `XCTestBundlePath` and leaves
  /// `XCTestConfigurationFilePath` empty; older Xcode sets the configuration path.
  static func isUnitTestHost(environment: [String: String]) -> Bool {
    #if DEBUG
    ["XCTestBundlePath", "XCTestConfigurationFilePath"].contains { !(environment[$0] ?? "").isEmpty }
    #else
    false
    #endif
  }

  /// Opt-in rather than implied by `--uitesting`: marketing clips and App Store screenshots
  /// launch the same way and need real animations.
  static func disablesAnimations(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--disable-animations")
    #else
    false
    #endif
  }

  /// Debug-only: `--athletic-note-gallery` launches the public-profile "athletic details hidden" note on a stub
  /// service (add `--athletic-note-dismiss-fails` to make the dismiss request fail). False in Release.
  static func showsAthleticNoteGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--athletic-note-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--interaction-delete-gallery` launches the interaction detail screen on a stub service whose delete
  /// always fails. False in Release.
  static func showsInteractionDeleteGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--interaction-delete-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--offers-gallery` launches the offers screen on made-up data. False in Release.
  static func showsOffersGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--offers-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--read-only-gallery` launches the read-only banner, notice and forms on a made-up plan. False in Release.
  static func showsReadOnlyGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--read-only-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--public-metrics-gallery` launches the public profile tab on a made-up athlete's metrics.
  /// False in Release.
  static func showsPublicMetricsGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--public-metrics-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--profile-inbox-gallery` launches Player details > Inbox on an in-memory service. False in Release.
  static func showsProfileInboxGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--profile-inbox-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--shared-items-gallery` launches the shared items list and sign-out button on a temporary folder.
  /// False in Release.
  static func showsSharedItemsGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--shared-items-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--event-dates-gallery` launches the event picker, the filled message and its check on made-up
  /// events. False in Release.
  static func showsEventDatesGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--event-dates-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--forms-gallery` launches the add event, school and coach forms, no backend. False in Release.
  static func showsFormsGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--forms-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--recruiting-period-gallery <scenario>` launches the school page's recruiting period card for a
  /// made-up athlete, no backend. Nil in Release, so the argument is inert there.
  static func recruitingPeriodGalleryScenario(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--recruiting-period-gallery"),
          arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }

  /// Debug-only: `--area-coach-gallery <scenario>` launches an area coach screen for a made-up athlete, no
  /// backend. Nil in Release, so the argument is inert there.
  static func areaCoachGalleryScenario(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--area-coach-gallery"),
          arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }

  /// Debug-only: `--period-note-gallery <scenario>` launches a screen that shows a recruiting period note (or the
  /// explainer) for a made-up athlete, no backend. Nil in Release, so the argument is inert there.
  static func periodNoteGalleryScenario(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--period-note-gallery"),
          arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }

  /// Debug-only: `--recruiting-calendar-gallery <scenario>` launches the recruiting calendar for a made-up athlete,
  /// no backend. Nil in Release, so the argument is inert there.
  static func recruitingCalendarGalleryScenario(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--recruiting-calendar-gallery"),
          arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }

  /// Debug-only: `--motion-gallery` launches a backend-free screen with the paywall period picker, the
  /// hold-to-confirm button, the progress button and the skeleton reveal. False in Release.
  static func showsMotionGallery(arguments: [String]) -> Bool {
    #if DEBUG
    arguments.contains("--motion-gallery")
    #else
    false
    #endif
  }

  /// Debug-only: `--skeleton-gallery "Loading coaches"` launches a backend-free screen that shows
  /// `SkeletonListView` the way the list screens do while loading. Nil in Release, so the argument is inert there.
  static func skeletonGalleryLabel(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--skeleton-gallery"), arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }

  /// Debug-only: `--home-widgets-gallery new|established|loading|failed` launches the Home widget stack and its
  /// empty-widgets hint over fixed data, no backend. Nil in Release, so the argument is inert there.
  static func homeWidgetsGalleryScenario(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--home-widgets-gallery"), arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }

  /// Debug-only: `--guardian-claim-gallery signedIn|signedOut` launches the guardian claim screen over a made-up claim,
  /// no backend. Nil in Release, so the argument is inert there.
  static func guardianClaimGalleryScenario(arguments: [String]) -> String? {
    #if DEBUG
    guard let flag = arguments.firstIndex(of: "--guardian-claim-gallery"), arguments.indices.contains(flag + 1) else {
      return nil
    }
    return arguments[flag + 1]
    #else
    nil
    #endif
  }
}
