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
/// print(await monitor.isConnected) // true / false
///
/// for await status in await monitor.statusStream() {
///     print(status) // .connected / .disconnected
/// }
/// ```
///
/// ## As an Interceptor
/// ```swift
/// let client = APIClient(interceptors: [NetworkMonitor(), auth, guest])
/// // Throws NetworkError.noConnection immediately if offline
/// ```
public actor NetworkMonitor {

    // MARK: - Types

    public enum Status: Sendable {
        case connected
        case disconnected
    }

    // MARK: - State

    private let monitor: NWPathMonitor
    private let queue = DispatchQueue(label: "com.netkit.networkmonitor", qos: .utility)
    private var continuations: [UUID: AsyncStream<Status>.Continuation] = [:]

    public private(set) var status: Status = .connected
    public var isConnected: Bool { status == .connected }

    // MARK: - Init

    /// - Parameter requiredInterfaceType: Restrict monitoring to a specific
    ///   interface (e.g. `.wifi`, `.cellular`). Pass `nil` to monitor all interfaces.
    public init(requiredInterfaceType: NWInterface.InterfaceType? = nil) {
        monitor = requiredInterfaceType.map {
            NWPathMonitor(requiredInterfaceType: $0)
        } ?? NWPathMonitor()

        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let newStatus: Status = path.status == .satisfied ? .connected : .disconnected
            Task { await self.update(newStatus) }
        }
        monitor.start(queue: queue)
    }

    deinit { monitor.cancel() }

    // MARK: - Async Stream

    /// Emits the current `Status` immediately, then once on every connectivity change.
    /// Multiple concurrent streams are supported.
    public func statusStream() -> AsyncStream<Status> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Status>.makeStream()
        continuation.yield(status)
        continuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.unregister(id: id) }
        }
        return stream
    }

    // MARK: - Private

    private func update(_ newStatus: Status) {
        status = newStatus
        continuations.values.forEach { $0.yield(newStatus) }
    }

    private func unregister(id: UUID) {
        continuations.removeValue(forKey: id)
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
