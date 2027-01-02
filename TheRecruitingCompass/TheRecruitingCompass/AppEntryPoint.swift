import SwiftUI

/// Unit tests run inside the app process. Launching the real app there boots auth, Supabase, analytics,
/// crash reporting and the flag/entitlement/update stores — network and CPU no test asserts on — so the
/// test host gets an empty scene instead.
@main
enum AppEntryPoint {
  /// Captured at launch: XCTest may scrub its variables from the environment once the bundle loads.
  static let launchedAsUnitTestHost = LaunchEnvironment.isUnitTestHost(environment: ProcessInfo.processInfo.environment)

  static func main() {
    #if DEBUG
    if LaunchEnvironment.skeletonGalleryLabel(arguments: ProcessInfo.processInfo.arguments) != nil {
      SkeletonGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.homeWidgetsGalleryScenario(arguments: ProcessInfo.processInfo.arguments) != nil {
      HomeWidgetsGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.showsMotionGallery(arguments: ProcessInfo.processInfo.arguments) {
      MotionGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.showsAthleticNoteGallery(arguments: ProcessInfo.processInfo.arguments) {
      AthleticHiddenNoteGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.showsInteractionDeleteGallery(arguments: ProcessInfo.processInfo.arguments) {
      InteractionDeleteGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.showsReadOnlyGallery(arguments: ProcessInfo.processInfo.arguments) {
      ReadOnlyGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.showsProfileInboxGallery(arguments: ProcessInfo.processInfo.arguments) {
      ProfileInboxGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if LaunchEnvironment.showsFormsGallery(arguments: ProcessInfo.processInfo.arguments) {
      FormsGalleryApp.main()
      return
    }
    #endif
    #if DEBUG
    if launchedSheetGallery(arguments: ProcessInfo.processInfo.arguments) { return }
    #endif
    if launchedAsUnitTestHost {
      UnitTestHostApp.main()
    } else {
      TheRecruitingCompassApp.main()
    }
  }

  #if DEBUG
  /// The galleries for screens that open over the app. True when one launched.
  private static func launchedSheetGallery(arguments: [String]) -> Bool {
    if LaunchEnvironment.areaCoachGalleryScenario(arguments: arguments) != nil {
      AreaCoachGalleryApp.main()
      return true
    }
    if LaunchEnvironment.periodNoteGalleryScenario(arguments: arguments) != nil {
      PeriodNoteGalleryApp.main()
      return true
    }
    if LaunchEnvironment.recruitingPeriodGalleryScenario(arguments: arguments) != nil {
      RecruitingPeriodCardGalleryApp.main()
      return true
    }
    if LaunchEnvironment.recruitingCalendarGalleryScenario(arguments: arguments) != nil {
      RecruitingCalendarGalleryApp.main()
      return true
    }
    if LaunchEnvironment.showsPublicMetricsGallery(arguments: arguments) {
      PublicMetricsGalleryApp.main()
      return true
    }
    if LaunchEnvironment.showsEventDatesGallery(arguments: arguments) {
      EventDatesGalleryApp.main()
      return true
    }
    if LaunchEnvironment.showsOffersGallery(arguments: arguments) {
      OffersGalleryApp.main()
      return true
    }
    if LaunchEnvironment.showsSharedItemsGallery(arguments: arguments) {
      SharedItemsGalleryApp.main()
      return true
    }
    if LaunchEnvironment.guardianClaimGalleryScenario(arguments: arguments) != nil {
      GuardianClaimGalleryApp.main()
      return true
    }
    return false
  }
  #endif
}

private struct UnitTestHostApp: App {
  var body: some Scene {
    WindowGroup { EmptyView() }
  }
}
