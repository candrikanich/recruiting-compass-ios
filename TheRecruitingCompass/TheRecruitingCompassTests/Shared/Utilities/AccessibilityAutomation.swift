import Foundation
import XCTest

/// SwiftUI only builds its accessibility tree while an assistive client is on. XCUITest switches automation on
/// for the app it drives; a hosted unit test does it itself (the calls AccessibilitySnapshot makes). The setting
/// persists on the simulator, so it is switched off and checked off, then on and checked on: a broken call fails
/// every test that asks for it, even on a simulator an earlier run left with automation on. Test target only.
enum AccessibilityAutomation {
  private static let problem: String? = {
    guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
          let setter = dlsym(library, "_AXSSetAutomationEnabled"),
          let getter = dlsym(library, "_AXSAutomationEnabled") else {
      return "libAccessibility's automation calls were not found"
    }
    typealias Setter = @convention(c) (Int32) -> Void
    typealias Getter = @convention(c) () -> Int32
    let setEnabled = unsafeBitCast(setter, to: Setter.self)
    let isEnabled = unsafeBitCast(getter, to: Getter.self)
    setEnabled(0)
    guard isEnabled() == 0 else { return "accessibility automation did not switch off" }
    setEnabled(1)
    guard isEnabled() != 0 else { return "accessibility automation did not switch on" }
    return nil
  }()

  /// Switches automation on (once per process) and fails the calling test if that did not work.
  static func require(file: StaticString = #filePath, line: UInt = #line) {
    if let problem {
      XCTFail("Cannot read the accessibility tree: \(problem)", file: file, line: line)
    }
  }
}
