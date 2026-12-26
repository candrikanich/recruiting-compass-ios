//
//  AdaptiveHStackVStack.swift
//  TheRecruitingCompass
//
//  Responsive layout that displays children in HStack on wide screens, VStack on narrow screens
//

import SwiftUI

/// Displays content in HStack on iPad/wide screens, VStack on iPhone/narrow screens or at accessibility text sizes.
/// Decided from the environment, not `ViewThatFits`: inside a Form row that could measure one layout and draw the
/// other, leaving the row too short and cutting off whatever came last.
struct AdaptiveHStackVStack<Content: View>: View {
  let spacing: CGFloat
  @ViewBuilder let content: Content

  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(spacing: CGFloat = 16, @ViewBuilder content: () -> Content) {
    self.spacing = spacing
    self.content = content()
  }

  var body: some View {
    let isWide = sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
    let layout = isWide ? AnyLayout(HStackLayout(spacing: spacing)) : AnyLayout(VStackLayout(spacing: spacing))
    layout { content }
  }
}

#Preview("Two Fields") {
  Form {
    AdaptiveHStackVStack {
      TextField("First name", text: .constant(""))
        .textFieldStyle(.roundedBorder)

      TextField("Last name", text: .constant(""))
        .textFieldStyle(.roundedBorder)
    }
  }
}
