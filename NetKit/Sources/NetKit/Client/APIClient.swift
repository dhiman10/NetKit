//
//  APIClient.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//

import Foundation

public final class APIClient: APIClientProtocol, @unchecked Sendable  {
    private let session: URLSession
    private let baseURL: String
    private let interceptors: [any RequestInterceptor]
    private let retryPolicy: RetryPolicy
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    private let refreshCoordinator = RefreshCoordinator()

    public init(
        session: URLSession = .shared,
        baseURL: String = APIConfig.baseURL,
        interceptors: [any RequestInterceptor] = [],
        retryPolicy: RetryPolicy = .default,
        decoder: JSONDecoder = JSONDecoder(),
        encoder: JSONEncoder = JSONEncoder()
    ) {
        self.session      = session
        self.baseURL      = baseURL
        self.interceptors = interceptors
        self.retryPolicy  = retryPolicy
        self.decoder      = decoder
        self.encoder      = encoder
    }

    public func send<T: Decodable & Sendable>(_ request: APIRequest) async throws -> T {
        try await retryPolicy.execute {
            let (data, response) = try await self.executeRequest(request)
            try self.validateResponse(response)
            return try self.decodeJSON(T.self, from: data)
        }
    }

    public func sendData(_ request: APIRequest) async throws -> Data {
        try await retryPolicy.execute {
            let (data, response) = try await self.executeRequest(request)
            try self.validateResponse(response)
            return data
        }
    }

    public func sendVoid(_ request: APIRequest) async throws {
        try await retryPolicy.execute {
            let (_, response) = try await self.executeRequest(request)
            try self.validateResponse(response)
        }
    }

    // On 401, attempts one silent token refresh then retries once.
    private func executeRequest(_ request: APIRequest) async throws -> (Data, URLResponse) {
        let urlRequest = try await buildRequest(request)
        let (data, response) = try await session.data(for: urlRequest)

        guard let http = response as? HTTPURLResponse, http.statusCode == 401,
              let refresher = tokenRefreshInterceptor else {
            return (data, response)
        }

        try await refreshCoordinator.refresh(using: refresher)
        let retryRequest = try await buildRequest(request)
        return try await session.data(for: retryRequest)
    }

    private func buildRequest(_ request: APIRequest) async throws -> URLRequest {
        var urlRequest = try request.build(fallbackBaseURL: baseURL, encoder: encoder)
        for interceptor in interceptors {
            urlRequest = try await interceptor.intercept(urlRequest)
        }
        return urlRequest
    }

    private var tokenRefreshInterceptor: (any TokenRefreshInterceptor)? {
        for interceptor in interceptors {
            if let refresher = interceptor as? (any TokenRefreshInterceptor) { return refresher }
        }
        return nil
    }

    private func decodeJSON<T: Decodable & Sendable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try decoder.decode(type, from: data) }
        catch { throw NetworkError.decoding(error) }
    }

    private func validateResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw NetworkError.invalidResponse }
        switch http.statusCode {
        case 200...299: return
        case 401:       throw NetworkError.unauthorized
        case 403:       throw NetworkError.forbidden
        case 408:       throw NetworkError.timeout
        case 429:       throw NetworkError.rateLimitExceeded
        case 400...499: throw NetworkError.clientError(http.statusCode)
        case 500...599: throw NetworkError.serverError(http.statusCode)
        default:        throw NetworkError.serverError(http.statusCode)
        }
    }
}

// MARK: - RefreshCoordinator

/// Ensures only one token refresh runs at a time across concurrent requests.
/// Any caller that arrives while a refresh is in progress awaits the same Task
/// rather than triggering a duplicate refresh.
private actor RefreshCoordinator {
    private var ongoingRefresh: Task<Void, Error>?

    func refresh(using refresher: any TokenRefreshInterceptor) async throws {
        if let existing = ongoingRefresh {
            try await existing.value
            return
        }

        let task = Task<Void, Error> { try await refresher.refreshToken() }
        ongoingRefresh = task
        defer { ongoingRefresh = nil }
        try await task.value
    }
}
