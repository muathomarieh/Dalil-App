import Crypto
import Foundation

/// Production driver for any S3-compatible bucket (AWS S3, Cloudflare R2, MinIO…).
/// Issues SigV4 query-presigned PUT URLs (path-style), so bytes go straight to the bucket.
///
/// TODO: a presigned PUT cannot enforce the 10 MB limit; enforce it with a bucket rule or a
/// size-checking worker, or switch to a presigned POST policy with `content-length-range`.
struct S3ObjectStorage: ObjectStorage {
    let config: AppConfig.S3
    let mediaBaseURL: String
    let ttl: TimeInterval

    func makeUploadTicket(for key: UploadKey, userID: UUID) throws -> UploadTicket {
        let host = config.endpoint.host.map { host in
            config.endpoint.port.map { "\(host):\($0)" } ?? host
        } ?? ""
        let scheme = config.endpoint.scheme ?? "https"
        let path = "/\(SigV4Presigner.encode(config.bucket))/\(SigV4Presigner.encode(key.value))"

        let presigner = SigV4Presigner(
            accessKeyID: config.accessKeyID,
            secretAccessKey: config.secretAccessKey,
            region: config.region,
            service: "s3"
        )
        let query = presigner.presignedQuery(
            method: "PUT",
            host: host,
            encodedPath: path,
            signedHeaders: ["content-type": key.contentType.rawValue],
            expires: Int(ttl),
            date: Date()
        )
        return UploadTicket(
            uploadURL: "\(scheme)://\(host)\(path)?\(query)",
            method: "PUT",
            headers: ["Content-Type": key.contentType.rawValue],
            publicURL: "\(mediaBaseURL)/\(key.value)"
        )
    }
}

/// AWS Signature Version 4, query-string ("presigned URL") flavour.
/// https://docs.aws.amazon.com/AmazonS3/latest/API/sigv4-query-string-auth.html
struct SigV4Presigner: Sendable {
    let accessKeyID: String
    let secretAccessKey: String
    let region: String
    let service: String

    /// Returns the canonical, signed query string (without the leading `?`).
    func presignedQuery(
        method: String,
        host: String,
        encodedPath: String,
        signedHeaders: [String: String],
        expires: Int,
        date: Date
    ) -> String {
        let (amzDate, day) = Self.timestamps(date)
        let scope = "\(day)/\(region)/\(service)/aws4_request"

        var headers = signedHeaders.reduce(into: [String: String]()) { result, pair in
            result[pair.key.lowercased()] = pair.value.trimmingCharacters(in: .whitespaces)
        }
        headers["host"] = host
        let headerNames = headers.keys.sorted()
        let signedHeaderList = headerNames.joined(separator: ";")

        let params: [(String, String)] = [
            ("X-Amz-Algorithm", "AWS4-HMAC-SHA256"),
            ("X-Amz-Credential", "\(accessKeyID)/\(scope)"),
            ("X-Amz-Date", amzDate),
            ("X-Amz-Expires", String(expires)),
            ("X-Amz-SignedHeaders", signedHeaderList),
        ]
        let canonicalQuery = params
            .map { (Self.encode($0.0), Self.encode($0.1)) }
            .sorted { $0.0 < $1.0 }
            .map { "\($0.0)=\($0.1)" }
            .joined(separator: "&")

        let canonicalHeaders = headerNames.map { "\($0):\(headers[$0] ?? "")\n" }.joined()
        let canonicalRequest = [
            method, encodedPath, canonicalQuery, canonicalHeaders, signedHeaderList, "UNSIGNED-PAYLOAD",
        ].joined(separator: "\n")

        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            scope,
            Self.hex(SHA256.hash(data: Data(canonicalRequest.utf8))),
        ].joined(separator: "\n")

        let signingKey = [day, region, service, "aws4_request"].reduce(
            SymmetricKey(data: Data("AWS4\(secretAccessKey)".utf8))
        ) { key, component in
            SymmetricKey(data: Data(HMAC<SHA256>.authenticationCode(for: Data(component.utf8), using: key)))
        }
        let signature = Self.hex(HMAC<SHA256>.authenticationCode(for: Data(stringToSign.utf8), using: signingKey))
        return "\(canonicalQuery)&X-Amz-Signature=\(signature)"
    }

    /// RFC 3986 percent-encoding of everything except unreserved characters.
    static func encode(_ string: String) -> String {
        var allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        allowed.remove(charactersIn: "")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }

    private static func timestamps(_ date: Date) -> (amzDate: String, day: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let day = String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        return (day + String(format: "T%02d%02d%02dZ", c.hour ?? 0, c.minute ?? 0, c.second ?? 0), day)
    }

    private static func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
