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

/// Attaches a static Bearer token to every request.
///
/// For dynamic token refresh use `AuthInterceptor` from `CoreAuth`.
public struct BearerTokenInterceptor: RequestInterceptor {
    private let token: String

    public init(token: String) {
        self.token = token
    }

    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        var r = request
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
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
