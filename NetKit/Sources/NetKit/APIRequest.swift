//
//  APIRequest.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//


import Foundation

public struct APIRequest {
    public let endpoint: Endpoint
    public let baseURL: String
    
    public init(endpoint: Endpoint, baseURL: String = APIConfig.baseURL) {
        self.endpoint = endpoint
        self.baseURL = baseURL
    }

    public func build() throws -> URLRequest {
        var components = URLComponents(string: self.baseURL)
        components?.path = endpoint.path
        components?.queryItems = endpoint.queryItems

        guard let url = components?.url else {
            throw NetworkError.invalidURL
        }

        var request = URLRequest(url: url, timeoutInterval: APIConfig.timeoutInterval)
        request.httpMethod = endpoint.method.rawValue
        
        // Set Content-Type automatically when a body is present
        if endpoint.body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        
        // Custom headers — can override Content-Type
        endpoint.headers?.forEach {
            request.setValue($0.value, forHTTPHeaderField: $0.key)
        }
        
        // Encode body as JSON
        if let body = endpoint.body {
            request.httpBody = try JSONEncoder().encode(AnyEncodable(body))
        }

        return request
    }
}

// MARK: - AnyEncodable

/// Type eraser — allows `any Encodable` to be passed to `JSONEncoder`.
private struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void

    init(_ value: any Encodable) {
        _encode = { try value.encode(to: $0) }
    }

    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}
