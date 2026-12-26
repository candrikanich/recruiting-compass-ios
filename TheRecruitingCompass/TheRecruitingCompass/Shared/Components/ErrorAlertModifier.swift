import SwiftUI

extension View {
  /// Shows `message` until it's closed, then clears it. An alert can't appear over a sheet its own screen has open, so
  /// a sheet that saves needs its own, with `when` holding the screen's back meanwhile.
  func errorAlert(_ message: Binding<String?>, when isActive: Bool = true) -> some View {
    alert(
      "Error",
      isPresented: Binding(
        get: { isActive && message.wrappedValue != nil },
        set: { if !$0 { message.wrappedValue = nil } }
      ),
      presenting: message.wrappedValue
    ) { _ in
    } message: { text in
      Text(text)
    }
  }
}
