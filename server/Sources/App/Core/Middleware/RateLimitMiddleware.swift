import Vapor

/// Decides whether a request may proceed. Swap the no-op for a Redis/in-memory
/// token bucket later without touching route registration.
protocol RateLimiter: Sendable {
    /// Returns `false` when the caller identified by `key` exceeded its budget for `bucket`.
    func allow(key: String, bucket: String) async -> Bool
}

struct NoopRateLimiter: RateLimiter {
    func allow(key: String, bucket: String) async -> Bool { true }
}

/// Route-group hook for rate limiting (applied to the auth endpoints today).
struct RateLimitMiddleware: AsyncMiddleware {
    let bucket: String
    let limiter: any RateLimiter

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let key = request.remoteAddress?.ipAddress ?? "unknown"
        guard await limiter.allow(key: key, bucket: bucket) else {
            throw APIError(.tooManyRequests, .badRequest, "Too many requests. Try again later.")
        }
        return try await next.respond(to: request)
    }
}

extension Application {
    private struct RateLimiterKey: StorageKey {
        typealias Value = any RateLimiter
    }

    var rateLimiter: any RateLimiter {
        get { storage[RateLimiterKey.self] ?? NoopRateLimiter() }
        set { storage[RateLimiterKey.self] = newValue }
    }
}
