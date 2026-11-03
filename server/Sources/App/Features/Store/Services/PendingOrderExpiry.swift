import Fluent
import NIOConcurrencyHelpers
import Vapor

/// In-process scheduler that cancels checkouts left in `pendingPayment` for longer than
/// `ORDER_PAYMENT_TIMEOUT_MINUTES` (default 30) and puts their stock back, every
/// `ORDER_EXPIRY_INTERVAL_SECONDS` (default 60; `0` disables it, the default under `swift test`).
///
/// Runs only for `serve` (not `migrate` / `seed`). Safe with several instances: each sweep claims
/// orders with `FOR UPDATE SKIP LOCKED` (`OrderTransitions.expireUnpaid`).
struct PendingOrderExpiry: LifecycleHandler {
    let timeout: TimeInterval
    let interval: TimeInterval

    private let task = NIOLockedValueBox<Task<Void, Never>?>(nil)

    init(timeout: TimeInterval, interval: TimeInterval) {
        self.timeout = timeout
        self.interval = interval
    }

    func didBootAsync(_ application: Application) async throws {
        guard interval > 0, application.isServeCommand else { return }
        application.logger.info("Expiring unpaid orders after \(Int(timeout / 60)) min, checking every \(Int(interval)) s.")
        let worker = Task { [timeout, interval] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    return
                }
                await Self.sweep(application, timeout: timeout)
            }
        }
        task.withLockedValue { $0 = worker }
    }

    func shutdownAsync(_ application: Application) async {
        let worker = task.withLockedValue { current -> Task<Void, Never>? in
            defer { current = nil }
            return current
        }
        worker?.cancel()
        await worker?.value
    }

    /// One pass; failures are logged and retried on the next tick.
    static func sweep(_ application: Application, timeout: TimeInterval) async {
        do {
            let expired = try await OrderTransitions.expireUnpaid(createdBefore: Date().addingTimeInterval(-timeout), on: application.db)
            if expired > 0 {
                application.logger.notice("Cancelled \(expired) unpaid order(s) older than \(Int(timeout / 60)) min.")
            }
        } catch {
            application.logger.warning("Unpaid-order expiry failed: \(String(reflecting: error))")
        }
    }
}

extension Application {
    /// `true` when this process runs the HTTP server (`serve`, also Vapor's default command)
    /// rather than `migrate`, `seed`, `routes`, …
    var isServeCommand: Bool {
        guard let command = environment.arguments.dropFirst().first else { return true }
        return command == "serve" || command.hasPrefix("-")
    }
}
