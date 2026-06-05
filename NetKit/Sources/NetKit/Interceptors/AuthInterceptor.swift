//
//  AuthInterceptor.swift
//  NetKit
//
//  Created by Dihman Das on 05.06.26.
//
import Foundation

public actor AuthInterceptor: TokenRefreshInterceptor {

    // MARK: - Types
    public struct Tokens: Sendable {
        
        public let access: String
        public let refresh: String
        
        public init(access: String, refresh: String) {
            self.access = access
            self.refresh = refresh
        }
    }
    
    // MARK: - State

    private var accessToken: String?
    private var refreshTokenValue: String?
    private let onRefresh: @Sendable (String) async throws -> Tokens
    private var isRefreshing = false

    // MARK: - Init

     /// - Parameter onRefresh: Called with the current refresh token when a 401
     ///   is received. Return fresh `Tokens`; they are stored automatically.
     public init(onRefresh: @escaping @Sendable (String) async throws -> Tokens) {
         self.onRefresh = onRefresh
     }
    
    /// Store tokens after a successful login.
    public func setTokens(access: String, refresh: String) {
        accessToken = access
        refreshTokenValue = refresh
    }
    
    /// Remove all tokens (call on logout).
    public func clearTokens() {
        accessToken = nil
        refreshTokenValue = nil
    }
    
    /// `true` when an access token is present.
    public var isAuthenticated: Bool { accessToken != nil }
    
    // MARK: - RequestInterceptor

    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        guard let token = accessToken else { return request }
        var r = request
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return r
    }
    
    // MARK: - TokenRefreshInterceptor

    public func refreshToken() async throws {
        guard !isRefreshing else { return }
        guard let current = refreshTokenValue else { throw NetworkError.tokenExpired }

        isRefreshing = true
        defer { isRefreshing = false }

        let tokens = try await onRefresh(current)
        accessToken = tokens.access
        refreshTokenValue = tokens.refresh
    }
}
