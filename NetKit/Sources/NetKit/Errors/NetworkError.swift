//
//  NetworkError.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//

import Foundation

/// Wraps any Error in a Sendable container for Swift 6 concurrency.
public struct SendableError: Error, Sendable, CustomStringConvertible, Equatable {

    public let message: String
    public let underlying: String

    public init(_ error: any Error) {
        message    = error.localizedDescription
        underlying = String(describing: error)
    }

    public var description: String { underlying }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.underlying == rhs.underlying
    }
}

// MARK: - NetworkError

/// All errors that can be thrown by CoreNetworking.
public enum NetworkError: LocalizedError, Sendable, Equatable {

    case invalidURL
    case invalidResponse
    case clientError(Int)
    case serverError(Int)
    case network(URLError)
    case decoding(SendableError)
    case rateLimitExceeded
    case unauthorized
    case forbidden
    case tokenExpired
    case noConnection
    case timeout
    case unknown(SendableError)

    // MARK: - Convenience Initialisers

    public static func decoding(_ error: any Error) -> Self {
        .decoding(SendableError(error))
    }

    public static func unknown(_ error: any Error) -> Self {
        .unknown(SendableError(error))
    }

    // MARK: - LocalizedError

    public var errorDescription: String? {
        switch self {
        case .invalidURL:               "Invalid URL."
        case .invalidResponse:          "Invalid response from server."
        case .clientError(let code):    "Client error (code: \(code))."
        case .serverError(let code):    "Server error (code: \(code))."
        case .network(let error):       error.localizedDescription
        case .decoding:                 "Failed to process data."
        case .rateLimitExceeded:        "Rate limit exceeded. Please wait before retrying."
        case .unauthorized:             "Unauthorized request."
        case .forbidden:                "You do not have permission to access this resource."
        case .tokenExpired:             "Session expired. Please log in again."
        case .noConnection:             "No internet connection."
        case .timeout:                  "Request timed out."
        case .unknown(let error):       error.message
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .network, .noConnection:           "Check your internet connection and try again."
        case .rateLimitExceeded:                "Wait a moment before retrying."
        case .serverError(let code)
            where code >= 500:                  "Server issue. Try again later."
        case .unauthorized, .forbidden:         "Check your credentials and try again."
        case .tokenExpired:                     "Please log in again."
        case .timeout:                          "Try again."
        default:                                nil
        }
    }

    // MARK: - Retryable

    /// Whether this error is worth retrying.
    public var isRetryable: Bool {
        switch self {
        case .noConnection, .timeout, .network, .rateLimitExceeded:     true
        case .serverError(let code):                                     code == 503
        case .clientError:                                               false
        default:                                                         false
        }
    }
}
