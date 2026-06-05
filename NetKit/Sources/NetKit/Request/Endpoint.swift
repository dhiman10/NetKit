//
//  Endpoint.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//

//  MIT License — see LICENSE file

import Foundation

/// Describes a single API endpoint.
///
/// Conform your endpoint enums or structs to this protocol
/// to define all the information needed to build a `URLRequest`.
///
/// ## Example
/// ```swift
/// struct SearchEndpoint: Endpoint {
///     var path: String { "/search/repositories" }
///     var method: HTTPMethod { .GET }
///     var queryItems: [URLQueryItem]? {
///         [URLQueryItem(name: "q", value: "swift")]
///     }
/// }
/// ```
public protocol Endpoint: Sendable {
    /// The path component of the URL e.g. `/users/octocat`
    var path: String { get }

    /// The HTTP method for the request.
    var method: HTTPMethod { get }

    /// Optional query parameters appended to the URL.
    var queryItems: [URLQueryItem]? { get }

    /// Optional HTTP headers. These are merged with any client-level headers.
    var headers: [String: String]? { get }

    /// Optional request body. Encoded as JSON automatically.
    var body: (any Encodable)? { get }

    /// Per-request timeout in seconds. Falls back to `APIConfig.timeoutInterval` when `nil`.
    var timeoutInterval: TimeInterval? { get }
}

// MARK: - Default Implementations

public extension Endpoint {
    var queryItems: [URLQueryItem]? { nil }
    var headers: [String: String]? { nil }
    var body: (any Encodable)? { nil }
    var timeoutInterval: TimeInterval? { nil }
}
