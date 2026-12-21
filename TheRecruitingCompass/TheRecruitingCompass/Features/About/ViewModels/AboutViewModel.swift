import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "AboutViewModel")

@Observable
@MainActor
final class AboutViewModel {

  nonisolated deinit {}
    var selectedSubject: FeedbackSubject = .general
    var message: String = ""
    var isLoading: Bool = false
    var submissionState: SubmissionState = .idle

    enum SubmissionState {
        case idle
        case success
        case failure(String)
    }

    /// Taps on the version row that reveal the TestFlight-only test crash.
    static let versionTapsToRevealTestCrash = 7

    private(set) var isTestCrashOffered = false
    var isTestCrashConfirmationShown = false

    private let feedbackService: FeedbackManaging
    private let isTestFlight: @Sendable () async -> Bool
    private let crash: () -> Void
    private var versionTaps = 0

    init(
        feedbackService: FeedbackManaging? = nil,
        isTestFlight: @escaping @Sendable () async -> Bool = { await TestFlightGate.current() },
        crash: @escaping () -> Void = CrashReporting.triggerTestCrash
    ) {
        self.feedbackService = feedbackService ?? FeedbackServiceImpl()
        self.isTestFlight = isTestFlight
        self.crash = crash
    }

    /// StoreKit is only asked from the 7th tap on, and again on each later tap until it answers yes.
    func registerVersionTap() async {
        versionTaps += 1
        guard versionTaps >= Self.versionTapsToRevealTestCrash, !isTestCrashOffered else { return }
        isTestCrashOffered = await isTestFlight()
    }

    /// Tapping the row only asks; nothing crashes until `confirmTestCrash()`.
    func requestTestCrash() {
        guard isTestCrashOffered else { return }
        isTestCrashConfirmationShown = true
    }

    func confirmTestCrash() {
        guard isTestCrashOffered else { return }
        crash()
    }

    var isFormValid: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var characterCount: Int {
        message.count
    }

    func submit() async {
        guard isFormValid, !isLoading else { return }
        isLoading = true
        submissionState = .idle
        defer { isLoading = false }

        do {
            try await feedbackService.submit(subject: selectedSubject, message: message)
            submissionState = .success
            message = ""
            selectedSubject = .general
            try? await Task.sleep(for: .seconds(5))
            submissionState = .idle
        } catch {
            logger.error("Feedback submission failed: \(error.localizedDescription)")
            submissionState = .failure(error.localizedDescription)
        }
    }
}
