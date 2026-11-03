import FluentPostgresDriver
import JWT
import Vapor

/// Converts every thrown error into the contract's `{ error, code, reason }` body.
/// Replaces Vapor's default `ErrorMiddleware`, so it must be the first middleware.
struct APIErrorMiddleware: AsyncMiddleware {
    let environment: Environment

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        do {
            return try await next.respond(to: request)
        } catch {
            let (status, body, headers) = map(error)
            if status.code >= 500 {
                request.logger.report(error: error)
            } else {
                request.logger.debug("\(status.code) \(body.code.rawValue): \(body.reason)")
            }
            let response = Response(status: status, headers: headers)
            do {
                try response.content.encode(body, as: .json)
            } catch {
                response.body = .init(string: #"{"error":true,"code":"internal","reason":"Encoding failure."}"#)
                response.headers.contentType = .json
            }
            return response
        }
    }

    private func map(_ error: any Error) -> (HTTPResponseStatus, ErrorBody, HTTPHeaders) {
        switch error {
        case let error as APIError:
            return (error.status, .init(error: true, code: error.code, reason: error.reason), error.headers)

        case let error as ValidationsError:
            return (.unprocessableEntity, .init(error: true, code: .validationFailed, reason: error.description), [:])

        case is DecodingError:
            return (.badRequest, .init(error: true, code: .badRequest, reason: "Malformed request body: \(String(describing: error))"), [:])

        case is JWTError:
            return (.unauthorized, .init(error: true, code: .unauthorized, reason: "Invalid or expired token."), [:])

        case let error as PSQLError where error.isUniqueViolation:
            return (.conflict, .init(error: true, code: .conflict, reason: "Resource already exists."), [:])

        case let error as PSQLError where error.isCheckViolation:
            let constraint = error.serverInfo?[.constraintName] ?? "constraint"
            return (.unprocessableEntity, .init(error: true, code: .validationFailed, reason: "Violates \(constraint)."), [:])

        case let error as any AbortError:
            let reason = error.status.code >= 500 && environment.isRelease ? "Something went wrong." : error.reason
            return (error.status, .init(error: true, code: APIErrorCode(status: error.status), reason: reason), error.headers)

        default:
            let reason = environment.isRelease ? "Something went wrong." : String(describing: error)
            return (.internalServerError, .init(error: true, code: .internal, reason: reason), [:])
        }
    }
}

extension PSQLError {
    var isUniqueViolation: Bool {
        serverInfo?[.sqlState] == "23505"
    }

    var isCheckViolation: Bool {
        serverInfo?[.sqlState] == "23514"
    }
}
