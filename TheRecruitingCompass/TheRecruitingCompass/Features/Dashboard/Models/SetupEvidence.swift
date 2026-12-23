import Foundation

/// What is known about the setup steps already done elsewhere. Home credits from this value and reruns when it
/// changes, so nothing that decides a credit can be left out of the trigger.
struct SetupEvidence: Hashable {
  var isProgressLoaded = false
  /// The saved progress is only a blank stand-in.
  var progressFailed = false
  /// nil while any profile input is loading or unreadable.
  var completeness: Double?
  var hasSchool = false
  var hasCoach = false
  var hasSport = false
  var hasAcademics = false
  var hasFamily = false
}

extension NuxProgressManager {
  func credit(_ evidence: SetupEvidence) {
    // A save made from the blank stand-in would overwrite what is hidden and dismissed on the server.
    guard evidence.isProgressLoaded, !evidence.progressFailed else { return }
    if evidence.hasSchool { completeItem(.firstSchool) }
    if evidence.hasCoach { completeItem(.firstCoach) }
    if let completeness = evidence.completeness, completeness >= 0.80 { completeItem(.profile80) }
    if evidence.hasSport { completeItem(.sport) }
    if evidence.hasAcademics { completeItem(.academics) }
    if evidence.hasFamily { completeItem(.inviteFamily) }
    if let completeness = evidence.completeness { updateProfileCompletion(percentage: completeness) }
  }
}
