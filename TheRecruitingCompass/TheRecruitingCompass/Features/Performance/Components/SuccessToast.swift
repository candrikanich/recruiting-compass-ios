import SwiftUI

struct SuccessToast: View {
  let message: String

  var body: some View {
    Text(message)
      .font(.brand(.subheadline))
      .fontWeight(.medium)
      .foregroundStyle(.white)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(Color.Brand.emerald700)
      .clipShape(Capsule())
      .brandShadowLg()
      .padding(.bottom, 20)
      .accessibilityLabel(message)
  }
}
