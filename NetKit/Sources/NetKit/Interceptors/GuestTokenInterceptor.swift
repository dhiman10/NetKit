//
//  GuestTokenInterceptor.swift
//  NetKit
//
//  Created by Dhiman Das on 05.06.26.
//

import Foundation

/// An actor-based interceptor that attaches a guest (anonymous) token
/// to requests that have no `Authorization` header yet.
///
/// Place this **after** `AuthInterceptor` in the chain so it only
/// fires for unauthenticated requests.
///
/// The guest token is fetched lazily on the first request and cached
/// until `invalidate()` is called.
///
/// ## Setup
/// ```swift
/// let guest = GuestTokenInterceptor {
///     let response = try await authService.fetchGuestToken()
///     return response.token
/// }
///
/// let client = APIClient(interceptors: [authInterceptor, guest])
/// ```
public actor GuestTokenInterceptor: TokenRefreshInterceptor {

    // MARK: - State

    private var guestToken: String?
    private var ongoingFetch: Task<String, Error>?
    private let fetchToken: @Sendable () async throws -> String

    // MARK: - Init

    /// - Parameter fetchToken: Called once to fetch the guest token from your
    ///   server. The result is cached until `invalidate()` is called.
    public init(fetchToken: @escaping @Sendable () async throws -> String) {
        self.fetchToken = fetchToken
    }

    // MARK: - RequestInterceptor

    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        // Skip if a real token is already set (e.g. by AuthInterceptor)
        guard request.value(forHTTPHeaderField: "Authorization") == nil else {
            return request
        }

        let token = try await resolveToken()
        var r = request
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return r
    }

    // MARK: - Public API

    /// Clears the cached guest token. The next request will fetch a fresh one.
    public func invalidate() {
        guestToken = nil
        ongoingFetch = nil
    }

    // MARK: - TokenRefreshInterceptor

    /// Called automatically by `APIClient` on a 401.
    /// Invalidates the cached token so the next request fetches a fresh one.
    public func refreshToken() async throws {
        invalidate()
    }

    // MARK: - Private

    /// Returns the cached token, or fetches one. Concurrent callers share the
    /// same Task so only one network call is ever in flight at a time.
    private func resolveToken() async throws -> String {
        if let token = guestToken { return token }

        if let ongoing = ongoingFetch {
            return try await ongoing.value
        }

        let task = Task<String, Error> { [fetchToken] in try await fetchToken() }
        ongoingFetch = task
        defer { ongoingFetch = nil }

        let token = try await task.value
        guestToken = token
        return token
    }
}
