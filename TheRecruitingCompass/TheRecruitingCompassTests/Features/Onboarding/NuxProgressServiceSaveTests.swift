import Foundation
import Supabase
import Testing
@testable import TheRecruitingCompass

/// ios#729: the service must fail a save it cannot send under the requesting account, and send nothing.
@Suite("NuxProgressServiceImpl — save pre-flight")
struct NuxProgressServiceSaveTests {

  private final class Sent: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []
    var count: Int { lock.withLock { requests.count } }
    var isEmpty: Bool { lock.withLock { requests.isEmpty } }
    func record(_ request: URLRequest) { lock.withLock { requests.append(request) } }
  }

  private let requester = UUID()
  private let baseURL = URL(string: "https://api.example.test")

  private func makeService(
    baseURL: URL?, session: NuxSaveSession?, sent: Sent, status: Int = 200
  ) -> NuxProgressServiceImpl {
    let client = SupabaseClient(supabaseURL: URL(string: "https://example.test")!, supabaseKey: "k")
    return NuxProgressServiceImpl(
      supabaseManager: SupabaseManager(client: client),
      apiBaseURL: { baseURL },
      currentSession: { session },
      send: { request in
        sent.record(request)
        return HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      }
    )
  }

  private func save(_ service: NuxProgressServiceImpl) async -> NuxProgressAPIError? {
    do {
      try await service.saveNuxProgress(userId: requester.uuidString, progress: .empty)
      return nil
    } catch {
      return error as? NuxProgressAPIError
    }
  }

  @Test func refusesASessionBelongingToAnotherAccountAndSendsNothing() async {
    let sent = Sent()
    let other = NuxSaveSession(accessToken: "t", userId: UUID())
    let service = makeService(baseURL: baseURL, session: other, sent: sent)

    let error = await save(service)

    #expect(error == .accountChanged)
    #expect(sent.isEmpty)
  }

  @Test func missingAPIBaseURLFailsTheSaveAndSendsNothing() async {
    let sent = Sent()
    let mine = NuxSaveSession(accessToken: "t", userId: requester)
    let service = makeService(baseURL: nil, session: mine, sent: sent)

    #expect(await save(service) == .notConfigured)
    #expect(sent.isEmpty)
  }

  @Test func missingSessionFailsTheSaveAndSendsNothing() async {
    let sent = Sent()
    let service = makeService(baseURL: baseURL, session: nil, sent: sent)

    #expect(await save(service) == .noSession)
    #expect(sent.isEmpty)
  }

  @Test func matchingSessionSendsOneBearerPatch() async {
    let sent = Sent()
    let mine = NuxSaveSession(accessToken: "tok", userId: requester)
    let service = makeService(baseURL: baseURL, session: mine, sent: sent)

    #expect(await save(service) == nil)
    #expect(sent.count == 1)
  }

  @Test func nonOKStatusIsAServerError() async {
    let sent = Sent()
    let mine = NuxSaveSession(accessToken: "tok", userId: requester)
    let service = makeService(baseURL: baseURL, session: mine, sent: sent, status: 503)

    #expect(await save(service) == .serverError(503))
  }
}
