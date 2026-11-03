import Vapor

/// Machine-readable error codes from API.md §0.
enum APIErrorCode: String, Codable, Sendable {
    case badRequest = "bad_request"
    case unauthorized
    case forbidden
    case notFound = "not_found"
    case conflict
    case validationFailed = "validation_failed"
    case paymentFailed = "payment_failed"
    /// 503 — temporarily unavailable (checkout disabled, Apple unreachable). Safe to retry later.
    case unavailable
    case `internal`

    init(status: HTTPResponseStatus) {
        switch status.code {
        case 401: self = .unauthorized
        case 403: self = .forbidden
        case 404: self = .notFound
        case 409: self = .conflict
        case 422: self = .validationFailed
        case 402: self = .paymentFailed
        case 503: self = .unavailable
        case 400..<500: self = .badRequest
        default: self = .internal
        }
    }
}

/// The error type thrown by feature code. Carries an explicit contract code.
struct APIError: AbortError, Sendable {
    let status: HTTPResponseStatus
    let code: APIErrorCode
    let reason: String

    init(_ status: HTTPResponseStatus, _ code: APIErrorCode? = nil, _ reason: String) {
        self.status = status
        self.code = code ?? APIErrorCode(status: status)
        self.reason = reason
    }

    static func badRequest(_ reason: String) -> APIError { .init(.badRequest, .badRequest, reason) }
    static func unauthorized(_ reason: String = "Authentication required.") -> APIError { .init(.unauthorized, .unauthorized, reason) }
    static func forbidden(_ reason: String = "You are not allowed to do this.") -> APIError { .init(.forbidden, .forbidden, reason) }
    static func notFound(_ reason: String = "Not found.") -> APIError { .init(.notFound, .notFound, reason) }
    static func conflict(_ reason: String) -> APIError { .init(.conflict, .conflict, reason) }
    static func validation(_ reason: String) -> APIError { .init(.unprocessableEntity, .validationFailed, reason) }
}

/// Wire shape of every non-2xx response: `{ error, code, reason }`.
struct ErrorBody: Content {
    let error: Bool
    let code: APIErrorCode
    let reason: String
}
