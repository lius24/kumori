import Foundation

/// Runs async jobs strictly one after another, in call order. Used to keep Word exports from interleaving.
public actor SerialQueue {
  private var tail: Task<Void, Never>?
  /// Jobs submitted and not yet finished, including the one running now.
  public private(set) var pending = 0

  public init() {}

  public func run<T: Sendable>(_ job: @escaping @Sendable () async throws -> T) async throws -> T {
    pending += 1
    let previous = tail
    let task = Task<T, Error> {
      await previous?.value
      return try await job()
    }
    tail = Task { _ = try? await task.value }
    defer { pending -= 1 }
    return try await task.value
  }
}
