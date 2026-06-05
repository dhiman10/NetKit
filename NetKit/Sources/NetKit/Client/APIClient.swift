//
//  APIClient.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//


import Foundation

final class APIClient: APIClientProtocol {
    
    private let session: URLSession
    private let baseURL: String
    private let interceptors: [any RequestInterceptor]

    public init(
        session: URLSession = .shared,
        baseURL: String = APIConfig.baseURL,
        interceptors: [any RequestInterceptor] = []
    ) {
        self.session      = session
        self.baseURL      = baseURL
        self.interceptors = interceptors
    }
    
    func send<T: Decodable>(_ request: APIRequest) async throws -> T {
        
        do {
            // 1. Build raw URLRequest
            let resolved = APIRequest(endpoint: request.endpoint, baseURL: baseURL)

            var urlRequest = try resolved.build()
            
            // 2. Run interceptor chain — auth, tracing, etc.
            for interceptor in interceptors {
                urlRequest = try await interceptor.intercept(urlRequest)
            }
            
            // 3. Send
            let (data, response) = try await session.data(for: urlRequest)
            
            // 4. Validate HTTP status
            try validateResponse(response)
            
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                throw NetworkError.decoding(error)
            }
            
        } catch let error as NetworkError {
            throw error
            
        } catch let error as URLError {
            throw NetworkError.network(error)
            
        } catch {
            throw NetworkError.unknown(error)
        }
    }
    
    private func validateResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw NetworkError.invalidResponse
        }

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
