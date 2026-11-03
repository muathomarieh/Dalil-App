import Fluent
import Vapor

enum IdentityProvider: String, Codable, CaseIterable, Sendable {
    case apple
    case google
}

/// Links an external identity (Apple / Google `sub`) to a Dalil user.
final class AuthIdentity: Model, @unchecked Sendable {
    static let schema = "auth_identities"

    @ID(key: .id) var id: UUID?
    @Parent(key: "user_id") var user: User
    @Enum(key: "provider") var provider: IdentityProvider
    @Field(key: "provider_subject") var providerSubject: String
    @OptionalField(key: "email") var email: String?
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(userID: UUID, provider: IdentityProvider, providerSubject: String, email: String?) {
        self.$user.id = userID
        self.provider = provider
        self.providerSubject = providerSubject
        self.email = email
    }
}
