import SwiftUI

/// The 1080x1080 offer / commitment card, laid out in fixed points to match web `shareCardCanvas.ts`.
/// Fonts are fixed sizes on purpose: the rendered image must not change with Dynamic Type.
struct ShareCardView: View {
  static let side: CGFloat = 1080
  static let maxTextWidth: CGFloat = side - 160

  let content: ShareCardContent
  let logo: UIImage?
  let schoolLines: ShareCardTextFit.Result

  private enum Palette {
    static let background = Color(hex: "152b12")
    static let band = Color(hex: "1d3b19")
    static let headline = Color(hex: "86efac")
    static let athlete = Color(hex: "f5f5f0")
    static let details = Color(hex: "d6d3cd")
    static let brand = Color(hex: "a8a29e")
    static let initials = Color(hex: "2d5a27")
  }

  private static func body(_ size: CGFloat, medium: Bool = false) -> Font {
    .custom(medium ? "Barlow-Medium" : "Barlow-SemiBold", fixedSize: size)
  }

  var body: some View {
    ZStack(alignment: .top) {
      Palette.background
      VStack(spacing: 0) {
        Spacer(minLength: 0)
        brandBand
      }
      VStack(spacing: 0) {
        Text(content.headline.uppercased())
          .font(Self.body(44))
          .foregroundStyle(Palette.headline)
          .lineLimit(1)
          .frame(width: Self.maxTextWidth, height: 52)
          .padding(.top, 88)
        logoTile.padding(.top, 40)
        schoolName.padding(.top, 100 - schoolLines.size * 0.2)
        athleteAndDetails
      }
    }
    .frame(width: Self.side, height: Self.side)
    .environment(\.colorScheme, .light)
  }

  @ViewBuilder private var logoTile: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 40).fill(Color.white)
      if let logo {
        Image(uiImage: logo)
          .resizable()
          .scaledToFit()
          .padding(36)
      } else {
        Text(content.schoolInitials)
          .font(.custom("BarlowSemiCondensed-Bold", fixedSize: 110))
          .foregroundStyle(Palette.initials)
      }
    }
    .frame(width: 260, height: 260)
  }

  @ViewBuilder private var schoolName: some View {
    VStack(spacing: 0) {
      ForEach(Array(schoolLines.lines.enumerated()), id: \.offset) { _, line in
        Text(line)
          .font(.custom("BarlowSemiCondensed-Bold", fixedSize: schoolLines.size))
          .foregroundStyle(Color.white)
          .lineLimit(1)
          .frame(width: Self.maxTextWidth, height: schoolLines.size * 1.05)
      }
    }
  }

  @ViewBuilder private var athleteAndDetails: some View {
    if !content.athleteName.isEmpty {
      Text(content.athleteName)
        .font(Self.body(60))
        .foregroundStyle(Palette.athlete)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(width: Self.maxTextWidth, height: 72)
        .padding(.top, 24)
    }
    if !content.details.isEmpty {
      Text(content.details)
        .font(Self.body(40, medium: true))
        .foregroundStyle(Palette.details)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(width: Self.maxTextWidth, height: 48)
    }
  }

  @ViewBuilder private var brandBand: some View {
    HStack(spacing: 16) {
      Image("AppLogo")
        .resizable()
        .scaledToFit()
        .frame(width: 56, height: 56)
      Text("The Recruiting Compass")
        .font(Self.body(34, medium: true))
        .foregroundStyle(Palette.brand)
    }
    .frame(maxWidth: .infinity)
    .frame(height: 150)
    .background(Palette.band)
  }
}
