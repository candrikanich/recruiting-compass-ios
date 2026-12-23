import XCTest
@testable import TheRecruitingCompass

/// The rule in the extension's Info.plist decides when the share sheet offers the app. iOS reports nothing when it's
/// wrong: the app just isn't offered.
final class ShareActivationRuleTests: XCTestCase {
  private let link = ["public.url"]
  private let pdf = ["com.adobe.pdf"]
  private let pdfFile = ["com.adobe.pdf", "public.file-url"]
  private let photo = ["public.png"]
  private let photoFile = ["public.jpeg", "public.file-url"]
  private let page = ["com.apple.property-list"]
  private let text = ["public.plain-text"]

  /// `items` holds, for each shared item, the types of each of its attachments.
  private func isOffered(_ items: [[[String]]]) throws -> Bool {
    let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
    let info = try XCTUnwrap(Bundle(url: plugIns.appending(path: "TheRecruitingCompassShare.appex"))?.infoDictionary)
    let rule = (info as NSDictionary).value(forKeyPath: "NSExtension.NSExtensionAttributes.NSExtensionActivationRule")
    let shared = ["extensionItems": items.map { ["attachments": $0.map { ["registeredTypeIdentifiers": $0] }] }]
    return NSPredicate(format: try XCTUnwrap(rule as? String)).evaluate(with: shared)
  }

  func test_onePageOrLink_isOffered() throws {
    for items in [[[link]], [[link, page]], [[link, text]], [[photo, link]], [[photoFile, link]]] {
      XCTAssertTrue(try isOffered(items), "\(items)")
    }
  }

  /// Safari hands over a PDF's address along with it.
  func test_onePDF_isOffered() throws {
    for items in [[[pdf]], [[pdfFile]], [[pdf, link]], [[pdf], [link]], [[pdf + link]]] {
      XCTAssertTrue(try isOffered(items), "\(items)")
    }
  }

  func test_otherFiles_areNotOffered() throws {
    for items in [[[photo]], [[photoFile]], [[["public.mpeg-4", "public.file-url"]]], [[text]]] {
      XCTAssertFalse(try isOffered(items), "\(items)")
    }
  }

  /// Only one is kept per share, so the rest would be lost without a word.
  func test_severalAtOnce_areNotOffered() throws {
    for items in [[[pdf, pdf]], [[pdf], [pdf]], [[pdf, link], [pdf, link]], [[link, link]], [[link], [link]]] {
      XCTAssertFalse(try isOffered(items), "\(items)")
    }
  }
}
