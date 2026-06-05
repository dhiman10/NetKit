# NetKit

A lightweight, modern Swift networking library built for **Swift 6 strict concurrency**.

- No third-party dependencies
- Full `async/await` support
- Actor-based thread safety
- Automatic token refresh + guest token fallback
- Exponential backoff retry
- Network reachability monitoring

---

## Requirements

| Platform | Minimum Version |
|----------|----------------|
| iOS      | 15.0+          |
| macOS    | 13.0+          |
| watchOS  | 9.0+           |
| tvOS     | 16.0+          |
| Swift    | 6.0+           |

---

## Installation

### Swift Package Manager

In Xcode go to **File → Add Package Dependencies** and enter the repository URL.

Or add it manually to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/dhiman10/NetKit.git", from: "0.1.0")
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: ["NetKit"]
    )
]
```

---

## Quick Start

```swift
import NetKit

// 1. Configure base URL at app startup
APIConfig.baseURL = "https://api.example.com"
APIConfig.timeoutInterval = 30

// 2. Set up interceptors
let auth = AuthInterceptor { refreshToken in
    let response = try await myAuthService.refresh(token: refreshToken)
    return .init(access: response.accessToken, refresh: response.refreshToken)
}

let guest = GuestTokenInterceptor {
    try await myAuthService.fetchGuestToken()
}

let monitor = NetworkMonitor()

// 3. Create client
let client = APIClient(
    interceptors: [monitor, auth, guest],
    retryPolicy: .default
)

// 4. Make a request
let user: User = try await client.send(APIRequest(endpoint: UserEndpoint.profile))
```

---

## Defining Endpoints

Conform any `struct` or `enum` to `Endpoint`:

```swift
struct UserEndpoint: Endpoint {
    var path: String { "/users/me" }
    var method: HTTPMethod { .GET }
}

struct CreatePostEndpoint: Endpoint {
    let title: String
    let body: String

    var path: String { "/posts" }
    var method: HTTPMethod { .POST }
    var body: (any Encodable)? { 
        ["title": title, "body": body] 
    }
}

struct SearchEndpoint: Endpoint {
    let query: String

    var path: String { "/search" }
    var method: HTTPMethod { .GET }
    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "q", value: query)]
    }
    var timeoutInterval: TimeInterval? { 10 } // override global timeout
}
```

### `Endpoint` properties

| Property | Type | Required | Default |
|---|---|---|---|
| `path` | `String` | ✅ | — |
| `method` | `HTTPMethod` | ✅ | — |
| `queryItems` | `[URLQueryItem]?` | ❌ | `nil` |
| `headers` | `[String: String]?` | ❌ | `nil` |
| `body` | `(any Encodable)?` | ❌ | `nil` |
| `timeoutInterval` | `TimeInterval?` | ❌ | `APIConfig.timeoutInterval` |

---

## Auth — Access & Refresh Tokens

`AuthInterceptor` manages your access and refresh tokens. It attaches a `Bearer` header to every request and automatically refreshes the token on a `401`.

```swift
let auth = AuthInterceptor { refreshToken in
    // Call your auth server
    let response = try await authService.refresh(token: refreshToken)
    return .init(access: response.accessToken, refresh: response.refreshToken)
}

// After login
await auth.setTokens(access: "eyJ...", refresh: "dGh...")

// On logout
await auth.clearTokens()

// Check state
await auth.isAuthenticated // Bool
```

### How refresh works

1. Request gets a `401`
2. `APIClient` calls `auth.refreshToken()`
3. Your closure fetches new tokens from the server
4. Tokens are stored automatically
5. Original request is retried once with the new token

---

## Guest Token

`GuestTokenInterceptor` provides an anonymous token for unauthenticated users. It only fires if no `Authorization` header has been set by a previous interceptor.

```swift
let guest = GuestTokenInterceptor {
    try await authService.fetchGuestToken()
}
```

- Token is fetched **lazily** on the first request and cached
- Automatically invalidated and re-fetched on a `401`
- Skipped entirely when the user is logged in

**Interceptor order matters:**

```swift
// Always: monitor → auth → guest
APIClient(interceptors: [monitor, auth, guest])
```

---

## Retry Policy

Automatically retries failed requests with **exponential backoff**.

```swift
// Default — 3 retries: 0.5s → 1.0s → 2.0s
APIClient(retryPolicy: .default)

// No retries
APIClient(retryPolicy: .none)

// Custom
APIClient(retryPolicy: RetryPolicy(maxAttempts: 5, baseDelay: 1.0))
```

### Retryable errors

| Error | Retried |
|---|---|
| `.noConnection` | ✅ |
| `.timeout` | ✅ |
| `.network(URLError)` | ✅ |
| `.serverError(503)` | ✅ |
| `.serverError(429)` | ✅ |
| `.unauthorized` | ❌ |
| `.decoding` | ❌ |
| `CancellationError` | ❌ (propagates immediately) |

---

## Network Reachability

`NetworkMonitor` uses Apple's `Network` framework to track connectivity.

```swift
let monitor = NetworkMonitor()

// Simple check
monitor.isConnected // Bool

// Monitor only WiFi
let wifiMonitor = NetworkMonitor(requiredInterfaceType: .wifi)

// Observe changes
for await status in monitor.statusStream() {
    switch status {
    case .connected:    showOnlineBanner()
    case .disconnected: showOfflineBanner()
    }
}
```

As an interceptor, it throws `NetworkError.noConnection` **before** a request is sent, saving the cost of a failed network call.

---

## Custom Interceptors

Implement `RequestInterceptor` to modify every request:

```swift
public struct MyInterceptor: RequestInterceptor {
    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        var r = request
        r.setValue("MyApp/1.0", forHTTPHeaderField: "User-Agent")
        return r
    }
}
```

### Built-in interceptors

| Interceptor | What it does |
|---|---|
| `AuthInterceptor` | Attaches Bearer token, handles refresh |
| `GuestTokenInterceptor` | Fallback anonymous token |
| `NetworkMonitor` | Throws `.noConnection` when offline |
| `AcceptJSONInterceptor` | Sets `Accept: application/json` |
| `RequestIDInterceptor` | Adds `X-Request-ID` UUID header |

---

## Error Handling

All errors are typed as `NetworkError`:

```swift
do {
    let user: User = try await client.send(APIRequest(endpoint: .profile))
} catch let error as NetworkError {
    switch error {
    case .noConnection:        // show offline UI
    case .unauthorized:        // redirect to login
    case .tokenExpired:        // session expired
    case .timeout:             // request timed out
    case .serverError(let code): // 5xx error
    case .decoding(let err):   // JSON decode failed
    case .rateLimitExceeded:   // 429 received
    default: break
    }
} catch is CancellationError {
    // request was cancelled
}
```

---

## Cancellation

Cancellation is built in via Swift's structured concurrency. Wrap `send()` in a `Task` and cancel it:

```swift
let task = Task {
    let users: [User] = try await client.send(APIRequest(endpoint: .users))
}

// Cancel the request
task.cancel()
```

---

## Configuration

```swift
// Set once at app startup
APIConfig.baseURL        = "https://api.example.com"
APIConfig.timeoutInterval = 30  // seconds, default
```

---

## Version History

| Version | Date | Changes |
|---|---|---|
| `0.1.0` | 2026-06-05 | Initial release — Auth, Guest token, Retry, Network Monitor |

---

## License

NetKit is available under the MIT license. See the LICENSE file for details.
