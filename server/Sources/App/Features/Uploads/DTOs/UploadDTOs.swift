import Vapor

struct CreateUploadRequest: Content, Validatable {
    let kind: UploadKind
    let contentType: UploadContentType

    static func validations(_ validations: inout Validations) {
        validations.add("kind", as: String.self, is: .in(UploadKind.allCases.map(\.rawValue)))
        validations.add("contentType", as: String.self, is: .in(UploadContentType.allCases.map(\.rawValue)))
    }
}

/// API.md §6 upload ticket.
struct UploadTicket: Content, Equatable {
    let uploadURL: String
    let method: String
    let headers: [String: String]
    let publicURL: String
}
