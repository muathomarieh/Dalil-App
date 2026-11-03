import Vapor

struct AuthController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let auth = routes.grouped("auth")
        auth.post("register", use: register)
        auth.post("login", use: login)
        auth.post("apple", use: apple)
        auth.post("google", use: google)
        auth.post("refresh", use: refresh)
        auth.post("logout", use: logout)
    }

    @Sendable
    func register(req: Request) async throws -> Response {
        try RegisterRequest.validate(content: req)
        let body = try req.content.decode(RegisterRequest.self)
        let response = try await AuthService(req: req).register(body)
        return try await response.encodeResponse(status: .created, for: req)
    }

    @Sendable
    func login(req: Request) async throws -> AuthResponse {
        try LoginRequest.validate(content: req)
        return try await AuthService(req: req).login(try req.content.decode(LoginRequest.self))
    }

    @Sendable
    func apple(req: Request) async throws -> AuthResponse {
        try AppleSignInRequest.validate(content: req)
        let body = try req.content.decode(AppleSignInRequest.self)
        return try await AuthService(req: req).socialSignIn(
            provider: .apple, token: body.identityToken, displayName: body.displayName, userType: body.userType
        )
    }

    @Sendable
    func google(req: Request) async throws -> AuthResponse {
        try GoogleSignInRequest.validate(content: req)
        let body = try req.content.decode(GoogleSignInRequest.self)
        return try await AuthService(req: req).socialSignIn(
            provider: .google, token: body.idToken, displayName: nil, userType: body.userType
        )
    }

    @Sendable
    func refresh(req: Request) async throws -> AuthResponse {
        try RefreshRequest.validate(content: req)
        return try await AuthService(req: req).refresh(try req.content.decode(RefreshRequest.self).refreshToken)
    }

    @Sendable
    func logout(req: Request) async throws -> HTTPStatus {
        try RefreshRequest.validate(content: req)
        try await req.refreshTokens.revoke(try req.content.decode(RefreshRequest.self).refreshToken)
        return .noContent
    }
}
