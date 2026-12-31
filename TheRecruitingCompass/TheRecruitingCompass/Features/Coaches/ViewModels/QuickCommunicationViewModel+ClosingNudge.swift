import Foundation

/// The suggestion to end with a question. Mirrors web `MessageComposer.vue`.
extension QuickCommunicationViewModel {
  /// Emails and texts only, until the athlete dismisses it.
  var closingNudge: ClosingNudge? {
    guard !isClosingNudgeDismissed, let channel = channel.nudgeChannel else { return nil }
    return ClosingNudge.find(in: editableBody, channel: channel, contact: contactWindowState, limit: bodyLimit)
  }

  func useClosingQuestion(_ option: ClosingNudge.Option) {
    editedBody = option.text
  }
}

private extension QuickCommunicationViewModel.SendChannel {
  var nudgeChannel: ClosingNudge.Channel? {
    switch self {
    case .email: .email
    case .text: .text
    case .dm: nil
    }
  }
}
