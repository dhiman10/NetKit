//
//  LoggingInterceptor.swift
//  NetKit
//
//  Created by Dhiman Das on 05.06.26.
//

import Foundation

/// Logs outgoing requests to any destination you choose.
///
/// Place this **last** in the interceptor chain so it sees the fully-built
/// request after all other interceptors (e.g. auth headers) have run.
///
/// ## Setup
/// ```swift
/// let client = APIClient(interceptors: [
///     NetworkMonitor(),
///     auth,
///     LoggingInterceptor(level: .headers)   // ← last, sees full request
/// ])
/// ```
///
/// ## Custom logger (e.g. os.log)
/// ```swift
/// let logging = LoggingInterceptor(level: .body) { message in
///     logger.debug("\(message)")
/// }
/// ```
public struct LoggingInterceptor: RequestInterceptor {

    // MARK: - Level

    public enum Level: Sendable {
        /// No output.
        case none
        /// `→ METHOD URL`
        case basic
        /// Basic + all request headers.
        case headers
        /// Headers + request body (pretty-printed if valid UTF-8 JSON).
        case body
    }

    // MARK: - State

    public typealias Logger = @Sendable (String) -> Void

    private let level: Level
    private let logger: Logger

    // MARK: - Init

    /// - Parameters:
    ///   - level: How much detail to log. Defaults to `.basic`.
    ///   - logger: Where to send the output. Defaults to `print`.
    public init(
        level: Level = .basic,
        logger: @escaping Logger = { print($0) }
    ) {
        self.level  = level
        self.logger = logger
    }

    // MARK: - RequestInterceptor

    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        guard level != .none else { return request }

        var lines: [String] = []

        let method = request.httpMethod ?? "?"
        let url    = request.url?.absoluteString ?? "?"
        lines.append("→ \(method) \(url)")

        if level == .headers || level == .body {
            request.allHTTPHeaderFields?
                .sorted { $0.key < $1.key }
                .forEach { lines.append("  \($0.key): \($0.value)") }
        }

        if level == .body, let data = request.httpBody {
            lines.append("")
            if let pretty = prettyPrinted(data) {
                lines.append(pretty)
            } else if let raw = String(data: data, encoding: .utf8) {
                lines.append("  \(raw)")
            } else {
                lines.append("  <\(data.count) bytes>")
            }
        }

        logger(lines.joined(separator: "\n"))
        return request
    }

    // MARK: - Private

    private func prettyPrinted(_ data: Data) -> String? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let pretty = try? JSONSerialization.data(withJSONObject: object, options: .prettyPrinted),
            let string = String(data: pretty, encoding: .utf8)
        else { return nil }

        return string
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { "  \($0)" }
            .joined(separator: "\n")
    }
}
