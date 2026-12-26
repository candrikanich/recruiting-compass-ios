import Foundation

/// A push inside the Events list's own navigation scope, so the list owns its zoom namespace.
enum EventDestination: Hashable, Sendable {
  case detail(String)
}
