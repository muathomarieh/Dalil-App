import JWT
import Vapor

struct UploadsController: RouteCollection {
    let storage: any ObjectStorage
    let local: LocalObjectStorage?

    func boot(routes: any RoutesBuilder) throws {
        let uploads = routes.grouped("uploads")
        uploads.grouped(AuthGuard()).post(use: create)

        if local != nil {
            uploads.on(
                .PUT, "local", ":key",
                body: .collect(maxSize: ByteCount(value: UploadKey.maxBytes)),
                use: putLocal
            )
        }
    }

    @Sendable
    func create(req: Request) async throws -> UploadTicket {
        try CreateUploadRequest.validate(content: req)
        let body = try req.content.decode(CreateUploadRequest.self)
        let key = UploadKey(kind: body.kind, contentType: body.contentType)
        return try storage.makeUploadTicket(for: key, userID: req.principal.userID)
    }

    /// Receives bytes for the `local` driver. Authorised by the signed URL; if a bearer token
    /// is also sent it must belong to the same user.
    @Sendable
    func putLocal(req: Request) async throws -> HTTPStatus {
        guard let local else { throw APIError.notFound() }
        guard let rawKey = req.parameters.get("key"), let key = UploadKey(rawKey) else {
            throw APIError.notFound("Unknown upload key.")
        }
        guard let uid = req.query[String.self, at: "uid"],
              let expires = req.query[Int.self, at: "exp"],
              let signature = req.query[String.self, at: "sig"],
              let signerID = local.verify(key: key, userID: uid, expires: expires, signature: signature)
        else {
            throw APIError.forbidden("Upload URL is invalid or expired.")
        }
        if req.headers.bearerAuthorization != nil {
            try await OptionalAuthentication.authenticate(req)
            guard try req.principal.userID == signerID else {
                throw APIError.forbidden("Upload URL belongs to another user.")
            }
        }
        guard req.headers.contentType?.serialize() == key.contentType.rawValue else {
            throw APIError.badRequest("Content-Type must be \(key.contentType.rawValue).")
        }
        guard let body = req.body.data, body.readableBytes > 0 else {
            throw APIError.badRequest("Empty upload.")
        }
        guard key.contentType.matches(Array(body.readableBytesView.prefix(16))) else {
            throw APIError.validation("File content does not match \(key.contentType.rawValue).")
        }

        let path = local.path(for: key)
        guard !FileManager.default.fileExists(atPath: path) else {
            throw APIError.conflict("This upload URL was already used.")
        }
        try FileManager.default.createDirectory(atPath: local.mediaDirectory, withIntermediateDirectories: true)
        try await req.fileio.writeFile(body, at: path)
        return .created
    }
}
