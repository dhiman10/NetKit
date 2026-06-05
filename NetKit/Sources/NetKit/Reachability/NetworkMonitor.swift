//
//  NetworkMonitor.swift
//  NetKit
//
//  Created by Dhiman Das on 05.06.26.
//

import Network
import Foundation

/// Monitors network connectivity using `NWPathMonitor`.
///
/// Use standalone to observe connection state, or add directly to
/// the `APIClient` interceptor chain to auto-throw `.noConnection`
/// before a request is even sent.
///
/// ## Standalone
/// ```swift
/// let monitor = NetworkMonitor()
/// print(monitor.isConnected) // true / false
///
/// for await status in monitor.statusStream() {
///     print(status) // .connected / .disconnected
/// }
/// ```
///
/// ## As an Interceptor
/// ```swift
/// let client = APIClient(interceptors: [NetworkMonitor(), auth, guest])
/// // Throws NetworkError.noConnection immediately if offline
/// ```
public final class NetworkMonitor: @unchecked Sendable {

    // MARK: - Types

    public enum Status: Sendable {
        case connected
        case disconnected
    }

    // MARK: - State

    private let monitor: NWPathMonitor
    private let queue = DispatchQueue(label: "com.netkit.networkmonitor", qos: .utility)

    public private(set) var status: Status = .disconnected
    public var isConnected: Bool { status == .connected }

    // MARK: - Init

    /// - Parameter requiredInterfaceType: Restrict monitoring to a specific
    ///   interface (e.g. `.wifi`, `.cellular`). Pass `nil` to monitor all interfaces.
    public init(requiredInterfaceType: NWInterface.InterfaceType? = nil) {
        self.monitor = requiredInterfaceType.map {
            NWPathMonitor(requiredInterfaceType: $0)
        } ?? NWPathMonitor()

        monitor.pathUpdateHandler = { [weak self] path in
            self?.status = path.status == .satisfied ? .connected : .disconnected
        }
        monitor.start(queue: queue)
    }

    deinit { monitor.cancel() }

    // MARK: - Async Stream

    /// Emits the current `Status` immediately then once on every connectivity change.
    ///
    /// Only one active stream is supported at a time — creating a new stream
    /// supersedes the previous one.
    public func statusStream() -> AsyncStream<Status> {
        AsyncStream { [weak self] continuation in
            guard let self else { continuation.finish(); return }

            continuation.yield(self.status)

            self.monitor.pathUpdateHandler = { [weak self] path in
                guard let self else { continuation.finish(); return }
                let newStatus: Status = path.status == .satisfied ? .connected : .disconnected
                self.status = newStatus
                continuation.yield(newStatus)
            }

            continuation.onTermination = { [weak self] _ in
                self?.monitor.pathUpdateHandler = { [weak self] path in
                    self?.status = path.status == .satisfied ? .connected : .disconnected
                }
            }
        }
    }
}

// MARK: - RequestInterceptor

extension NetworkMonitor: RequestInterceptor {
    /// Throws `NetworkError.noConnection` immediately if the device is offline,
    /// saving the cost of a failed network call.
    public func intercept(_ request: URLRequest) async throws -> URLRequest {
        guard isConnected else { throw NetworkError.noConnection }
        return request
    }
}
