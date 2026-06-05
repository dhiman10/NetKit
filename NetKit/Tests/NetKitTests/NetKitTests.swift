import Testing
import Foundation
@testable import NetKit

// MARK: - Dummy model

private struct Post: Codable, Sendable, Equatable {
    let id: Int
    let title: String
    let body: String
    let userId: Int
}

// MARK: - Endpoints

private struct PostEndpoint: Endpoint {
    let id: Int
    var path: String { "/posts/\(id)" }
    var method: HTTPMethod { .GET }
}

// MARK: - MockURLProtocol

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let (resp, data) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - Helpers

private func mockResponse(for request: URLRequest, status: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
}

private func mockClient(
    interceptors: [any RequestInterceptor] = [],
    handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
) -> APIClient {
    MockURLProtocol.handler = handler
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [MockURLProtocol.self]
    return APIClient(
        session: URLSession(configuration: config),
        baseURL: "https://mock.test",
        interceptors: interceptors,
        retryPolicy: .none
    )
}

private let dummyPost = Post(id: 1, title: "Test Title", body: "Test Body", userId: 42)

// MARK: - Mock Tests

@Suite("APIClient — Mock URLSession", .serialized)
struct APIClientMockTests {

    @Test("send<T> decodes a 200 JSON response")
    func decodesJSON() async throws {
        let data = try JSONEncoder().encode(dummyPost)
        let client = mockClient { req in (mockResponse(for: req, status: 200), data) }

        let result: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
        #expect(result == dummyPost)
    }

    @Test("sendData returns raw bytes on 200")
    func sendDataReturnsBytes() async throws {
        let expected = Data("raw bytes".utf8)
        let client = mockClient { req in (mockResponse(for: req, status: 200), expected) }

        let result = try await client.sendData(APIRequest(endpoint: PostEndpoint(id: 1)))
        #expect(result == expected)
    }

    @Test("sendVoid succeeds on 204")
    func sendVoidOn204() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 204), Data()) }
        try await client.sendVoid(APIRequest(endpoint: PostEndpoint(id: 1)))
    }

    @Test("throws .unauthorized on 401")
    func throws401() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 401), Data()) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.unauthorized to be thrown")
        } catch let error as NetworkError {
            #expect(error == .unauthorized)
        }
    }

    @Test("throws .forbidden on 403")
    func throws403() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 403), Data()) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.forbidden to be thrown")
        } catch let error as NetworkError {
            #expect(error == .forbidden)
        }
    }

    @Test("throws .clientError(404) on 404")
    func throws404() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 404), Data()) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.clientError(404) to be thrown")
        } catch let error as NetworkError {
            #expect(error == .clientError(404))
        }
    }

    @Test("throws .timeout on 408")
    func throws408() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 408), Data()) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.timeout to be thrown")
        } catch let error as NetworkError {
            #expect(error == .timeout)
        }
    }

    @Test("throws .rateLimitExceeded on 429")
    func throws429() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 429), Data()) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.rateLimitExceeded to be thrown")
        } catch let error as NetworkError {
            #expect(error == .rateLimitExceeded)
        }
    }

    @Test("throws .serverError(500) on 500")
    func throws500() async throws {
        let client = mockClient { req in (mockResponse(for: req, status: 500), Data()) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.serverError(500) to be thrown")
        } catch let error as NetworkError {
            #expect(error == .serverError(500))
        }
    }

    @Test("throws .decoding when body is not valid JSON")
    func throwsDecodingError() async throws {
        let garbage = Data("not json at all".utf8)
        let client = mockClient { req in (mockResponse(for: req, status: 200), garbage) }
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
            Issue.record("Expected NetworkError.decoding to be thrown")
        } catch let error as NetworkError {
            if case .decoding = error { } else {
                Issue.record("Expected .decoding, got \(error)")
            }
        }
    }

    @Test("AcceptJSONInterceptor sets Accept: application/json")
    func acceptJSONInterceptor() async throws {
        var capturedRequest: URLRequest?
        let data = try JSONEncoder().encode(dummyPost)

        let client = mockClient(interceptors: [AcceptJSONInterceptor()]) { req in
            capturedRequest = req
            return (mockResponse(for: req, status: 200), data)
        }
        let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))

        #expect(capturedRequest?.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test("RequestIDInterceptor attaches a valid UUID as X-Request-ID")
    func requestIDInterceptor() async throws {
        var capturedRequest: URLRequest?
        let data = try JSONEncoder().encode(dummyPost)

        let client = mockClient(interceptors: [RequestIDInterceptor()]) { req in
            capturedRequest = req
            return (mockResponse(for: req, status: 200), data)
        }
        let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))

        let header = capturedRequest?.value(forHTTPHeaderField: "X-Request-ID")
        #expect(header != nil)
        #expect(UUID(uuidString: header!) != nil)
    }
}

// MARK: - RetryPolicy Unit Tests

/// Reference-type counter safe to capture in @Sendable closures.
private final class Counter: @unchecked Sendable {
    var value = 0
}

@Suite("RetryPolicy")
struct RetryPolicyTests {

    @Test("RetryPolicy.none surfaces error immediately without retrying")
    func nonePolicy() async throws {
        let counter = Counter()
        do {
            try await RetryPolicy.none.execute {
                counter.value += 1
                throw NetworkError.serverError(500)
            }
            Issue.record("Expected error to be thrown")
        } catch let error as NetworkError {
            #expect(error == .serverError(500))
        }
        #expect(counter.value == 1)
    }

    @Test("RetryPolicy retries retryable errors up to maxAttempts")
    func retriesRetryableError() async throws {
        let counter = Counter()
        let policy = RetryPolicy(maxAttempts: 2, baseDelay: 0)
        do {
            try await policy.execute {
                counter.value += 1
                throw NetworkError.timeout
            }
        } catch {
            // Expected — exhausted retries
        }
        #expect(counter.value == 3) // 1 initial + 2 retries
    }

    @Test("RetryPolicy does not retry non-retryable errors")
    func noRetryOnNonRetryable() async throws {
        let counter = Counter()
        let policy = RetryPolicy(maxAttempts: 3, baseDelay: 0)
        do {
            try await policy.execute {
                counter.value += 1
                throw NetworkError.unauthorized
            }
        } catch {
            // Expected
        }
        #expect(counter.value == 1)
    }

    @Test("RetryPolicy succeeds if operation succeeds before max retries")
    func succeedsBeforeMaxRetries() async throws {
        let counter = Counter()
        let policy = RetryPolicy(maxAttempts: 3, baseDelay: 0)
        let result: Int = try await policy.execute {
            counter.value += 1
            if counter.value < 3 { throw NetworkError.timeout }
            return 42
        }
        #expect(result == 42)
        #expect(counter.value == 3)
    }
}

// MARK: - Live Integration Tests

@Suite("APIClient — Live (jsonplaceholder.typicode.com)")
struct APIClientLiveTests {

    @Test("Fetches and decodes a real post from JSONPlaceholder")
    func fetchRealPost() async throws {
        let client = APIClient(
            baseURL: "https://jsonplaceholder.typicode.com",
            interceptors: [AcceptJSONInterceptor()],
            retryPolicy: .none
        )
        let post: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 1)))
        #expect(post.id == 1)
        #expect(!post.title.isEmpty)
        #expect(post.userId > 0)
    }

    @Test("Throws .clientError(404) for a missing resource")
    func notFoundOnLiveServer() async throws {
        let client = APIClient(
            baseURL: "https://jsonplaceholder.typicode.com",
            retryPolicy: .none
        )
        do {
            let _: Post = try await client.send(APIRequest(endpoint: PostEndpoint(id: 99999)))
            Issue.record("Expected .clientError(404)")
        } catch let error as NetworkError {
            #expect(error == .clientError(404))
        }
    }
}
