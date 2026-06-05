# NetKit

A lightweight Swift networking library built for **Swift 6 strict concurrency**.

- No third-party dependencies
- Full `async/await` support
- Actor-based thread safety
- Automatic token refresh with concurrent-request deduplication
- Guest token fallback for unauthenticated users
- Exponential backoff retry
- Network reachability monitoring
- Request logging

---

## Requirements

| Platform | Minimum |
|----------|---------|
| iOS      | 15.0+   |
| macOS    | 13.0+   |
| watchOS  | 9.0+    |
| tvOS     | 16.0+   |
| Swift    | 6.0+    |

---

## Installation

### Swift Package Manager

In Xcode go to **File → Add Package Dependencies** and enter the repository URL.

Or add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/dhiman10/NetKit.git", from: "0.1.0")
],
targets: [
    .target(name: "YourTarget", dependencies: ["NetKit"])
]
```

---

## Quick Start

```swift
import NetKit

// 1. Set base URL at app startup (before any concurrent access)
APIConfig.baseURL = "https://api.example.com"

// 2. Set up interceptors
let auth = AuthInterceptor { refreshToken in
    let response = try await myAuthService.refresh(token: refreshToken)
    return .init(access: response.accessToken, refresh: response.refreshToken)
}

let guest = GuestTokenInterceptor {
    try await myAuthService.fetchGuestToken()
}

let monitor = NetworkMonitor()

// 3. Create client — order matters: monitor → auth → guest → logging
let client = APIClient(
    interceptors: [monitor, auth, guest, LoggingInterceptor(level: .basic)],
    retryPolicy: .default
)

// 4. Make requests
let user: User        = try await client.send(APIRequest(endpoint: UserEndpoint.profile))
let data: Data        = try await client.sendData(APIRequest(endpoint: UserEndpoint.avatar))
try await client.sendVoid(APIRequest(endpoint: UserEndpoint.logout))
```

---

## Defining Endpoints

Conform any `struct` or `enum` to `Endpoint`:

```swift
struct ProfileEndpoint: Endpoint {
    var path: String   { "/users/me" }
    var method: HTTPMethod { .GET }
}

struct CreatePostEndpoint: Endpoint {
    let title: String
    let body: String

    var path: String         { "/posts" }
    var method: HTTPMethod   { .POST }
    var body: (any Encodable)? { ["title": title, "body": body] }
}

struct SearchEndpoint: Endpoint {
    let query: String

    var path: String              { "/search" }
    var method: HTTPMethod        { .GET }
    var queryItems: [URLQueryItem]? { [.init(name: "q", value: query)] }
    var timeoutInterval: TimeInterval? { 10 }  // per-request timeout override
}
```

### Endpoint properties

| Property        | Type                  | Required | Default                   |
|-----------------|-----------------------|----------|---------------------------|
| `path`          | `String`              | Yes      | —                         |
| `method`        | `HTTPMethod`          | Yes      | —                         |
| `queryItems`    | `[URLQueryItem]?`     | No       | `nil`                     |
| `headers`       | `[String: String]?`   | No       | `nil`                     |
| `body`          | `(any Encodable)?`    | No       | `nil`                     |
| `timeoutInterval` | `TimeInterval?`     | No       | `APIConfig.timeoutInterval` |

### Supported HTTP methods

`GET` `HEAD` `POST` `PUT` `PATCH` `DELETE`

---

## Auth — Access & Refresh Tokens

`AuthInterceptor` is an `actor` that attaches a `Bearer` token to every request and silently refreshes it on a `401`.

```swift
let auth = AuthInterceptor { refreshToken in
    let response = try await authService.refresh(token: refreshToken)
    return .init(access: response.accessToken, refresh: response.refreshToken)
}

// After login
await auth.setTokens(access: "eyJ...", refresh: "dGh...")

// On logout
await auth.clearTokens()

// Check auth state
let loggedIn = await auth.isAuthenticated
```

### How 401 refresh works

1. Request receives a `401`
2. `APIClient` triggers a token refresh — concurrent requests share one refresh, never triggering duplicates
3. Your closure fetches new tokens from the server
4. Tokens are stored automatically
5. The original request is retried once with the new token

---

## Guest Token

`GuestTokenInterceptor` provides an anonymous `Bearer` token for unauthenticated users. It only fires when no `Authorization` header has been set by a previous interceptor.

```swift
let guest = GuestTokenInterceptor {
    try await authService.fetchGuestToken()
}
```

- Fetched **lazily** on the first request and cached
- Concurrent requests share one fetch — no duplicate calls
- Automatically invalidated and re-fetched on a `401`
- Skipped entirely when the user is logged in

---

## Interceptor Chain

Order matters. The recommended chain:

```
NetworkMonitor → AuthInterceptor → GuestTokenInterceptor → LoggingInterceptor
```

```swift
APIClient(interceptors: [monitor, auth, guest, LoggingInterceptor(level: .headers)])
```

- `NetworkMonitor` — first, so offline requests fail fast before reaching auth
- `AuthInterceptor` — attaches real token if logged in
- `GuestTokenInterceptor` — attaches guest token only if auth left the header empty
- `LoggingInterceptor` — last, so it sees the fully-built request with all headers

---

## Retry Policy

Retries failed requests with **exponential backoff**. Only retryable errors are retried — non-retryable errors surface immediately.

```swift
// Default — 3 retries: waits 0.5 s → 1.0 s → 2.0 s
APIClient(retryPolicy: .default)

// No retries
APIClient(retryPolicy: .none)

// Custom
APIClient(retryPolicy: RetryPolicy(maxAttempts: 5, baseDelay: 1.0))
```

### Retryable errors

| Error | Retried |
|-------|---------|
| `.noConnection` | Yes |
| `.timeout` | Yes |
| `.network(URLError)` | Yes |
| `.rateLimitExceeded` | Yes |
| `.serverError(503)` | Yes |
| `.unauthorized` | No |
| `.clientError` | No |
| `.decoding` | No |
| `CancellationError` | No — propagates immediately |

---

## Network Reachability

`NetworkMonitor` uses Apple's `Network` framework to track connectivity.

```swift
let monitor = NetworkMonitor()

// One-shot check
let online = await monitor.isConnected

// Restrict to a specific interface
let wifiMonitor = NetworkMonitor(requiredInterfaceType: .wifi)

// Observe changes over time
for await status in await monitor.statusStream() {
    switch status {
    case .connected:    showOnlineBanner()
    case .disconnected: showOfflineBanner()
    }
}
```

When used as an interceptor, `NetworkMonitor` throws `NetworkError.noConnection` before a request is even sent, saving the cost of a failed network call.

---

## Logging

`LoggingInterceptor` logs outgoing requests. Place it **last** in the chain so it sees all headers added by previous interceptors.

```swift
// Basic — logs "→ GET https://api.example.com/users/me"
LoggingInterceptor(level: .basic)

// Headers — basic + all request headers
LoggingInterceptor(level: .headers)

// Body — headers + request body (pretty-printed if JSON)
LoggingInterceptor(level: .body)

// Custom destination (e.g. os.log)
LoggingInterceptor(level: .body) { message in
    logger.debug("\(message)")
}
```

---

## Custom Interceptors

Implement `RequestInterceptor` to modify every outgoing request:

```swift
struct UserAgentInterceptor: RequestInterceptor {
    func intercept(_ request: URLRequest) async throws -> URLRequest {
        var r = request
        r.setValue("MyApp/1.0", forHTTPHeaderField: "User-Agent")
        return r
    }
}
```

To support silent token refresh on `401`, also conform to `TokenRefreshInterceptor`:

```swift
struct MyTokenInterceptor: TokenRefreshInterceptor {
    func intercept(_ request: URLRequest) async throws -> URLRequest { ... }
    func refreshToken() async throws { ... }
}
```

### Built-in interceptors

| Interceptor | What it does |
|---|---|
| `AuthInterceptor` | Attaches Bearer token, handles 401 refresh |
| `GuestTokenInterceptor` | Fallback anonymous token |
| `NetworkMonitor` | Throws `.noConnection` when offline |
| `LoggingInterceptor` | Logs outgoing requests at configurable verbosity |
| `AcceptJSONInterceptor` | Sets `Accept: application/json` |
| `RequestIDInterceptor` | Adds `X-Request-ID` UUID header for tracing |

---

## Error Handling

All errors are typed as `NetworkError`:

```swift
do {
    let user: User = try await client.send(APIRequest(endpoint: .profile))
} catch let error as NetworkError {
    switch error {
    case .noConnection:             // device is offline
    case .unauthorized:             // 401 — redirect to login
    case .forbidden:                // 403 — insufficient permissions
    case .tokenExpired:             // session expired
    case .timeout:                  // request timed out
    case .rateLimitExceeded:        // 429 — back off and retry
    case .clientError(let code):    // 4xx — bad request, not found, etc.
    case .serverError(let code):    // 5xx — server-side failure
    case .decoding(let err):        // JSON decode failed
    default: break
    }
} catch is CancellationError {
    // task was cancelled
}
```

`NetworkError` also provides:
- `errorDescription` — human-readable message
- `recoverySuggestion` — user-facing hint where applicable
- `isRetryable` — whether `RetryPolicy` will retry this error

---

## Cancellation

Cancellation flows through Swift structured concurrency. Wrap any call in a `Task` and cancel it:

```swift
let task = Task {
    let users: [User] = try await client.send(APIRequest(endpoint: .users))
}

task.cancel()
```

---

## Configuration

```swift
// Set once at app startup, before any concurrent access
APIConfig.baseURL         = "https://api.example.com"
APIConfig.timeoutInterval = 30  // seconds, default

// Override per-request via Endpoint.timeoutInterval
// Override per-client via APIClient(baseURL:)
```

### Advanced client setup

```swift
let client = APIClient(
    session: myURLSession,            // custom session (e.g. with pinned certs)
    baseURL: "https://api.example.com",
    interceptors: [monitor, auth, guest, logger],
    retryPolicy: RetryPolicy(maxAttempts: 3, baseDelay: 0.5),
    decoder: {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601
        return d
    }(),
    encoder: {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        return e
    }()
)
```

---

## Version History

| Version | Date | Notes |
|---------|------|-------|
| 0.1.0 | 2026-06-05 | Initial release |

---

## License

NetKit is available under the MIT license. See the LICENSE file for details.
