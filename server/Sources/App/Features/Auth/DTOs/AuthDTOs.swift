import Vapor

struct RegisterRequest: Content, Validatable {
    let email: String
    let password: String
    let displayName: String
    let userType: UserType

    static func validations(_ validations: inout Validations) {
        // Format is checked on the normalised value in `normalizedEmail()`: Vapor's `.email`
        // validator is case-sensitive and would reject "Alice@Example.com".
        validations.add("email", as: String.self, is: .count(3...254))
        // bcrypt only uses the first 72 bytes, so longer passwords are rejected rather than silently truncated.
        validations.add("password", as: String.self, is: .count(8...72))
        validations.add("displayName", as: String.self, is: .count(1...50))
        validations.add("userType", as: String.self, is: .in(UserType.allCases.map(\.rawValue)))
    }

    func normalizedEmail() throws -> String {
        let email = User.normalize(email: self.email)
        guard !Validator<String>.email.validate(email).isFailure else {
            throw APIError.validation("email is not a valid email address")
        }
        return email
    }
}

struct LoginRequest: Content, Validatable {
    let email: String
    let password: String

    static func validations(_ validations: inout Validations) {
        validations.add("email", as: String.self, is: !.empty)
        validations.add("password", as: String.self, is: !.empty)
    }
}

struct AppleSignInRequest: Content, Validatable {
    let identityToken: String
    let displayName: String?
    let userType: UserType?

    static func validations(_ validations: inout Validations) {
        validations.add("identityToken", as: String.self, is: !.empty)
        validations.add("displayName", as: String.self, is: .count(...50), required: false)
        validations.add("userType", as: String.self, is: .in(UserType.allCases.map(\.rawValue)), required: false)
    }
}

struct GoogleSignInRequest: Content, Validatable {
    let idToken: String
    let userType: UserType?

    static func validations(_ validations: inout Validations) {
        validations.add("idToken", as: String.self, is: !.empty)
        validations.add("userType", as: String.self, is: .in(UserType.allCases.map(\.rawValue)), required: false)
    }
}

struct RefreshRequest: Content, Validatable {
    let refreshToken: String

    static func validations(_ validations: inout Validations) {
        validations.add("refreshToken", as: String.self, is: !.empty)
    }
}

/// API.md §1 `AuthResponse`.
struct AuthResponse: Content {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let user: UserDTO
}
