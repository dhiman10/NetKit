//
//  RetryPolicy.swift
//  NetKit
//
//  Created by Dihman Das on 05.06.26.
//

import Foundation

/// Configures how `APIClient` retries failed requests.
///
/// ```swift
/// // 3 retries: waits 0.5 s, 1.0 s, then 2.0 s before each attempt.
/// let client = APIClient(retryPolicy: .default)
///
/// // No retries.
/// let client = APIClient(retryPolicy: .none)
///
/// // Custom policy.
/// let client = APIClient(retryPolicy: RetryPolicy(maxAttempts: 5, baseDelay: 1))
/// ```
public struct RetryPolicy: Sendable {

    /// Maximum number of retry attempts after the initial failure. `0` disables retrying.
    public let maxAttempts: Int

    /// Base delay in seconds between retries. Each attempt doubles this value (exponential backoff).
    public let baseDelay: TimeInterval

    public init(maxAttempts: Int = 3, baseDelay: TimeInterval = 0.5) {
        self.maxAttempts = maxAttempts
        self.baseDelay   = baseDelay
    }

    /// 3 retries with 0.5 s base delay (delays: 0.5 s → 1.0 s → 2.0 s).
    public static let `default` = RetryPolicy()

    /// No retries — every failure is surfaced immediately.
    public static let none = RetryPolicy(maxAttempts: 0, baseDelay: 0)

    /// Nanosecond sleep duration for `Task.sleep` before the given attempt (1-indexed).
    func delay(for attempt: Int) -> UInt64 {
        guard baseDelay > 0, attempt > 0 else { return 0 }
        let seconds = baseDelay * pow(2.0, Double(attempt - 1))
        return UInt64(seconds * 1_000_000_000)
    }

    // MARK: - Execute with Retry

    /// Runs `operation`, retrying on retryable errors with exponential backoff.
    /// Non-retryable errors are thrown immediately without retrying.
    func execute<T>(_ operation: @Sendable () async throws -> T) async throws -> T {
        var attempt = 0
        while true {
            do {
                return try await operation()
            } catch let error as NetworkError {
                guard error.isRetryable, attempt < maxAttempts else { throw error }
                attempt += 1
                let ns = delay(for: attempt)
                if ns > 0 { try await Task.sleep(nanoseconds: ns) }
            } catch let error as URLError {
                let wrapped = NetworkError.network(error)
                guard wrapped.isRetryable, attempt < maxAttempts else { throw wrapped }
                attempt += 1
                let ns = delay(for: attempt)
                if ns > 0 { try await Task.sleep(nanoseconds: ns) }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw NetworkError.unknown(error)
            }
        }
    }
}
