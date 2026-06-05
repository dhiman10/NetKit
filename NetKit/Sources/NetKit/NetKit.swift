// The Swift Programming Language
// https://docs.swift.org/swift-book

/// NetKit is a lightweight Swift networking library built for Swift 6 strict concurrency.
///
/// ## Quick Start
/// ```swift
/// // 1. Configure base URL at app startup
/// APIConfig.baseURL = "https://api.example.com"
///
/// // 2. Set up interceptors
/// let auth = AuthInterceptor { refreshToken in
///     let response = try await myAuthService.refresh(token: refreshToken)
///     return .init(access: response.accessToken, refresh: response.refreshToken)
/// }
///
/// let guest = GuestTokenInterceptor {
///     try await myAuthService.fetchGuestToken()
/// }
///
/// // 3. Create client
/// let monitor = NetworkMonitor()
/// let client = APIClient(
///     interceptors: [monitor, auth, guest],
///     retryPolicy: .default
/// )
///
/// // 4. Make a request
/// let user: User = try await client.send(APIRequest(endpoint: UserEndpoint.profile))
/// ```
///
/// ## Key Types
/// - ``APIClient`` — the main networking client
/// - ``AuthInterceptor`` — manages access + refresh tokens
/// - ``GuestTokenInterceptor`` — fallback anonymous token
/// - ``NetworkMonitor`` — monitors connectivity, throws `.noConnection` when offline
/// - ``RetryPolicy`` — configures exponential backoff retries
/// - ``RequestInterceptor`` — protocol for building custom interceptors
