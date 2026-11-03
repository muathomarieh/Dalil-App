import Crypto
import Vapor

/// Development driver: the "presigned" URL points back at this server
/// (`PUT /v1/uploads/local/:key?uid=&exp=&sig=`) and files are served by `FileMiddleware`
/// from `<LOCAL_STORAGE_PATH>/media/<key>` at `/media/<key>`.
///
/// Like an S3 presigned URL, the HMAC signature in the query string is the credential, so the
/// client can treat both drivers identically (send `headers`, nothing else).
struct LocalObjectStorage: ObjectStorage {
    let publicBaseURL: String
    let mediaBaseURL: String
    let rootDirectory: String
    let signingKey: SymmetricKey
    let ttl: TimeInterval

    init(config: AppConfig) {
        self.publicBaseURL = config.publicBaseURL
        self.mediaBaseURL = config.mediaBaseURL
        self.rootDirectory = config.localStorageRoot
        // Domain-separated from the JWT key even though both derive from JWT_SECRET.
        self.signingKey = SymmetricKey(data: SHA256.hash(data: Data("dalil.local-uploads:\(config.jwtSecret)".utf8)))
        self.ttl = config.uploadURLTTL
    }

    var mediaDirectory: String { rootDirectory + "/media" }

    func makeUploadTicket(for key: UploadKey, userID: UUID) throws -> UploadTicket {
        let expires = Int(Date().addingTimeInterval(ttl).timeIntervalSince1970)
        let uid = userID.uuidString.lowercased()
        let signature = sign(key: key, userID: uid, expires: expires)
        return UploadTicket(
            uploadURL: "\(publicBaseURL)/v1/uploads/local/\(key.value)?uid=\(uid)&exp=\(expires)&sig=\(signature)",
            method: "PUT",
            headers: ["Content-Type": key.contentType.rawValue],
            publicURL: "\(mediaBaseURL)/\(key.value)"
        )
    }

    /// Returns the signer's user id when the signature is valid and unexpired.
    func verify(key: UploadKey, userID: String, expires: Int, signature: String, now: Date = Date()) -> UUID? {
        guard expires >= Int(now.timeIntervalSince1970),
              let uuid = UUID(uuidString: userID),
              let mac = Data(hexString: signature),
              HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: Data(message(key: key, userID: userID, expires: expires).utf8), using: signingKey)
        else { return nil }
        return uuid
    }

    func path(for key: UploadKey) -> String {
        "\(mediaDirectory)/\(key.value)"
    }

    private func sign(key: UploadKey, userID: String, expires: Int) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message(key: key, userID: userID, expires: expires).utf8), using: signingKey)
        return Data(mac).map { String(format: "%02x", $0) }.joined()
    }

    private func message(key: UploadKey, userID: String, expires: Int) -> String {
        "PUT\n\(key.value)\n\(key.contentType.rawValue)\n\(userID.lowercased())\n\(expires)"
    }
}

extension Data {
    init?(hexString: String) {
        guard hexString.count.isMultiple(of: 2) else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(hexString.count / 2)
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}
