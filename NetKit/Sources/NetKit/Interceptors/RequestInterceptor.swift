//
//  RequestInterceptor.swift
//  CoreNetworking
//
//  Created by Dihman Das on 03.06.26.
//

import Foundation

public protocol RequestInterceptor: Sendable {
    /// Receives the current `URLRequest` and returns a modified copy.
    /// - Parameter request: The request built from the ``Endpoint``.
    /// - Returns: A modified `URLRequest`.
    /// - Throws: ``NetworkError`` or any error to abort the request.
    func intercept(_ request: URLRequest) async throws -> URLRequest
}

// MARK: - TokenRefreshInterceptor

/// A `RequestInterceptor` that can silently refresh credentials after a 401.
///
/// Add a conforming interceptor (e.g. `AuthInterceptor`) to `APIClient` to enable
/// automatic token refresh. `APIClient` calls `refreshToken()` on the first 401 it
/// encounters, then retries the original request once with updated credentials.
public protocol TokenRefreshInterceptor: RequestInterceptor {
    /// Called by `APIClient` when a 401 is received.
    /// Implementations should refresh and store the new token so that the next
    /// `intercept(_:)` call attaches it to the request.
    func refreshToken() async throws
}

// MARK: - Built-in Interceptors

/// Sets `Accept: application/json` on every request.
public struct AcceptJSONInterceptor: RequestInterceptor {
    public init() {}

    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        var r = request
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        return r
    }
}

/// Attaches a unique `X-Request-ID` UUID to every request for tracing.
public struct RequestIDInterceptor: RequestInterceptor {
    public init() {}

    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        var r = request
        r.setValue(UUID().uuidString, forHTTPHeaderField: "X-Request-ID")
        return r
    }
}
