import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// ios#825: status colors used as small text must keep 4.5:1 on the card and page surfaces in dark mode.
final class StatusColorContrastTests: XCTestCase {
  private let light = UITraitCollection(userInterfaceStyle: .light)
  private let dark = UITraitCollection(userInterfaceStyle: .dark)

  private let darkTextColors: [(String, Color)] = [
    ("errorRed", Color.errorRed),
    ("Semantic.danger", Color.Semantic.danger),
    ("warningOrange", Color.warningOrange),
    ("Semantic.warning", Color.Semantic.warning),
    ("successGreen", Color.successGreen),
    ("Semantic.success", Color.Semantic.success),
    ("amberGold", Color.amberGold)
  ]

  func test_statusText_meetsAA_onDarkCardAndBackground() {
    for (name, color) in darkTextColors {
      for surface in [Color.Surface.card, Color.Surface.background] {
        XCTAssertGreaterThanOrEqual(contrast(color, surface, dark), 4.5, "\(name) on dark surface")
      }
    }
  }

  func test_errorAndWarningText_meetsAA_onTheirTintedBackgrounds() {
    for traits in [light, dark] {
      let mode = traits.userInterfaceStyle.rawValue
      XCTAssertGreaterThanOrEqual(
        contrast(Color.warningOrange, flattened(Color.warningBackground, over: Color.Surface.card, traits), traits), 4.5,
        "warningOrange on warningBackground \(mode)")
      XCTAssertGreaterThanOrEqual(
        contrast(Color.errorRed, flattened(Color.errorBackground, over: Color.Surface.card, traits), traits),
        traits == dark ? 4.5 : 3.0, "errorRed on errorBackground \(mode)")
    }
  }

  func test_lightMode_redIsUnchanged() {
    XCTAssertEqual(rgb(Color.errorRed, light), rgb(Color.Brand.red600, light))
    XCTAssertEqual(rgb(Color.Semantic.danger, light), rgb(Color.Brand.red600, light))
  }

  func test_solidRedFill_keepsWhiteTextAA_inBothModes() {
    for traits in [light, dark] {
      XCTAssertGreaterThanOrEqual(contrast(.white, Color.Brand.red600, traits), 4.5)
    }
  }

  // MARK: - Helpers

  private func rgb(_ color: Color, _ traits: UITraitCollection) -> [CGFloat] {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    UIColor(color).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return [red, green, blue, alpha]
  }

  private func flattened(_ color: Color, over base: Color, _ traits: UITraitCollection) -> Color {
    let top = rgb(color, traits), bottom = rgb(base, traits)
    let alpha = top[3]
    return Color(
      red: top[0] * alpha + bottom[0] * (1 - alpha),
      green: top[1] * alpha + bottom[1] * (1 - alpha),
      blue: top[2] * alpha + bottom[2] * (1 - alpha))
  }

  private func luminance(_ color: Color, _ traits: UITraitCollection) -> Double {
    let channels = rgb(color, traits).prefix(3).map { Double($0) }.map {
      $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
  }

  private func contrast(_ first: Color, _ second: Color, _ traits: UITraitCollection) -> Double {
    let lumFirst = luminance(first, traits), lumSecond = luminance(second, traits)
    return (max(lumFirst, lumSecond) + 0.05) / (min(lumFirst, lumSecond) + 0.05)
  }
}
