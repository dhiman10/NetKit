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

    public init(
        session: URLSession = .shared,
        baseURL: String = APIConfig.baseURL,
        interceptors: [any RequestInterceptor] = [],
        retryPolicy: RetryPolicy = .default
    ) {
        self.session      = session
        self.baseURL      = baseURL
        self.interceptors = interceptors
        self.retryPolicy  = retryPolicy
    }

    public func send<T: Decodable & Sendable>(_ request: APIRequest) async throws -> T {
        try await retryPolicy.execute {
            let urlRequest = try await self.buildRequest(request)
            let (data, response) = try await self.session.data(for: urlRequest)

            // On 401, attempt one silent token refresh then retry once
            if let http = response as? HTTPURLResponse, http.statusCode == 401,
               let refresher = self.tokenRefreshInterceptor {
                try await refresher.refreshToken()
                let retryRequest = try await self.buildRequest(request)
                let (retryData, retryResponse) = try await self.session.data(for: retryRequest)
                try self.validateResponse(retryResponse)
                return try self.decodeJSON(T.self, from: retryData)
            }

            try self.validateResponse(response)
            return try self.decodeJSON(T.self, from: data)
        }
    }

    private func buildRequest(_ request: APIRequest) async throws -> URLRequest {
        let resolved = APIRequest(endpoint: request.endpoint, baseURL: baseURL)
        var urlRequest = try resolved.build()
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
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw NetworkError.decoding(error) }
    }

    private func validateResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw NetworkError.invalidResponse }
        switch http.statusCode {
        case 200...299: return
        case 401:       throw NetworkError.unauthorized
        case 403:       throw NetworkError.rateLimitExceeded
        case 408:       throw NetworkError.timeout
        case 429:       throw NetworkError.rateLimitExceeded
        case 500...599: throw NetworkError.serverError(http.statusCode)
        default:        throw NetworkError.serverError(http.statusCode)
        }
    }
}
