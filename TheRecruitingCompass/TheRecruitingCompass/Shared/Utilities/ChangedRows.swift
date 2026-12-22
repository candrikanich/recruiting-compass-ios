import Foundation
import Supabase

/// An update or delete that went through but changed nothing. Postgres answers a write refused by an access rule this
/// way, with no error, so without this check a refused delete looks like it worked and the item comes back later.
struct NothingChangedError: LocalizedError {
  var errorDescription: String? {
    String(localized: "That change wasn't saved. The item may already be gone, or you may not have permission.")
  }
}

extension PostgrestBuilder {
  /// `execute()` for an update or delete, throwing `NothingChangedError` when no row matched. Relies on the client's
  /// default of returning the changed rows, so don't combine it with `returning: .minimal`.
  func executeChangingRows() async throws {
    let response = try await execute()
    if let rows = try? JSONSerialization.jsonObject(with: response.data) as? [Any], rows.isEmpty {
      throw NothingChangedError()
    }
  }
}
