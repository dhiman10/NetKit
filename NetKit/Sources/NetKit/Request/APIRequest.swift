//
//  APIRequest.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//


import Foundation

public struct APIRequest: Sendable {
    public let endpoint: Endpoint
    public let baseURL: String?

    public init(endpoint: Endpoint, baseURL: String? = nil) {
        self.endpoint = endpoint
        self.baseURL = baseURL
    }

    public func build(
        fallbackBaseURL: String = APIConfig.baseURL,
        encoder: JSONEncoder = JSONEncoder()
    ) throws -> URLRequest {
        var components = URLComponents(string: baseURL ?? fallbackBaseURL)
        components?.path = endpoint.path
        components?.queryItems = endpoint.queryItems

        guard let url = components?.url else {
            throw NetworkError.invalidURL
        }

        let timeout = endpoint.timeoutInterval ?? APIConfig.timeoutInterval
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = endpoint.method.rawValue

        endpoint.headers?.forEach {
            request.setValue($0.value, forHTTPHeaderField: $0.key)
        }

        if let body = endpoint.body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(AnyEncodable(body))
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
