@testable import App
import XCTVapor

final class UploadsTests: AppTestCase {
    private let jpeg: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01]

    func testRequestingAnUploadRequiresAuth() async throws {
        try await app.test(.POST, "v1/uploads", beforeRequest: { req in
            try req.content.encode(["kind": "post", "contentType": "image/jpeg"])
        }, afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
    }

    func testLocalUploadRoundTrip() async throws {
        let session = try await register()
        let ticket = try await requestTicket(session.token, contentType: "image/jpeg")
        XCTAssertEqual(ticket.method, "PUT")
        XCTAssertEqual(ticket.headers, ["Content-Type": "image/jpeg"])
        XCTAssertTrue(ticket.publicURL.hasPrefix("http://localhost:8080/media/post-"))
        XCTAssertTrue(ticket.uploadURL.hasPrefix("http://localhost:8080/v1/uploads/local/post-"))

        do { let res = try await put(ticket, bytes: jpeg); XCTAssertEqual(res.status, .created, res.body.string) }
        // A ticket is single-use.
        do { let res = try await put(ticket, bytes: jpeg); self.assertError(res, .conflict, "conflict") }

        let mediaPath = try XCTUnwrap(URL(string: ticket.publicURL)?.path)
        try await app.test(.GET, mediaPath, afterResponse: { res async in
            XCTAssertEqual(res.status, .ok)
            XCTAssertEqual(Array(res.body.readableBytesView), self.jpeg)
        })

        // The public URL is accepted as a post image and as an avatar.
        try await app.test(.POST, "v1/posts", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(["category": AnyEncodable("food"), "imageURLs": AnyEncodable([ticket.publicURL])], as: .json)
        }, afterResponse: { res async in
            XCTAssertEqual(res.status, .created, res.body.string)
        })
        try await app.test(.PATCH, "v1/me", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(["avatarURL": ticket.publicURL])
        }, afterResponse: { res async throws in
            XCTAssertEqual(try res.content.decode(UserDTO.self).avatarURL, ticket.publicURL)
        })
    }

    func testTamperedOrMismatchedUploadsAreRejected() async throws {
        let session = try await register()
        let other = try await register()
        let ticket = try await requestTicket(session.token, contentType: "image/jpeg")

        let tampered = UploadTicket(
            uploadURL: ticket.uploadURL.replacingOccurrences(of: "sig=", with: "sig=00"),
            method: ticket.method, headers: ticket.headers, publicURL: ticket.publicURL
        )
        do { let res = try await put(tampered, bytes: jpeg); self.assertError(res, .forbidden, "forbidden") }
        do { let res = try await put(ticket, bytes: jpeg, contentType: "image/png"); self.assertError(res, .badRequest, "bad_request") }
        do { let res = try await put(ticket, bytes: Array("not an image".utf8)); self.assertError(res, .unprocessableEntity, "validation_failed") }
        do { let res = try await put(ticket, bytes: jpeg, token: other.token); self.assertError(res, .forbidden, "forbidden") }
        // Still unused, so the owner can complete it.
        do { let res = try await put(ticket, bytes: jpeg, token: session.token); XCTAssertEqual(res.status, .created) }
    }

    func testS3PresignerMatchesAWSReferenceVector() throws {
        // https://docs.aws.amazon.com/AmazonS3/latest/API/sigv4-query-string-auth.html (example)
        let presigner = SigV4Presigner(
            accessKeyID: "AKIAIOSFODNN7EXAMPLE",
            secretAccessKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
            region: "us-east-1",
            service: "s3"
        )
        let query = presigner.presignedQuery(
            method: "GET",
            host: "examplebucket.s3.amazonaws.com",
            encodedPath: "/test.txt",
            signedHeaders: [:],
            expires: 86400,
            date: Date(timeIntervalSince1970: 1_369_353_600) // 2013-05-24T00:00:00Z
        )
        XCTAssertTrue(
            query.hasSuffix("X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404"),
            query
        )
    }

    func testS3DriverProducesPresignedPut() throws {
        let storage = S3ObjectStorage(
            config: .init(
                endpoint: URL(string: "https://acct.r2.cloudflarestorage.com")!,
                bucket: "dalil-media", region: "auto", accessKeyID: "AK", secretAccessKey: "SK"
            ),
            mediaBaseURL: "https://media.dalil.app",
            ttl: 900
        )
        let key = UploadKey(kind: .avatar, contentType: .png)
        let ticket = try storage.makeUploadTicket(for: key, userID: UUID())
        XCTAssertTrue(ticket.uploadURL.hasPrefix("https://acct.r2.cloudflarestorage.com/dalil-media/\(key.value)?X-Amz-Algorithm=AWS4-HMAC-SHA256"))
        XCTAssertTrue(ticket.uploadURL.contains("X-Amz-SignedHeaders=content-type%3Bhost"))
        XCTAssertEqual(ticket.publicURL, "https://media.dalil.app/\(key.value)")
        XCTAssertEqual(ticket.headers, ["Content-Type": "image/png"])
    }

    // MARK: - Helpers

    private func requestTicket(_ token: String, contentType: String) async throws -> UploadTicket {
        var ticket: UploadTicket?
        try await app.test(.POST, "v1/uploads", headers: bearer(token), beforeRequest: { req in
            try req.content.encode(["kind": "post", "contentType": contentType])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            ticket = try res.content.decode(UploadTicket.self)
        })
        return try XCTUnwrap(ticket)
    }

    private func put(
        _ ticket: UploadTicket, bytes: [UInt8], contentType: String? = nil, token: String? = nil
    ) async throws -> XCTHTTPResponse {
        let path = try XCTUnwrap(ticket.uploadURL.components(separatedBy: "localhost:8080/").last)
        var headers = HTTPHeaders()
        headers.replaceOrAdd(name: .contentType, value: contentType ?? ticket.headers["Content-Type"] ?? "")
        if let token { headers.bearerAuthorization = .init(token: token) }
        return try await app.sendRequest(.PUT, path, headers: headers, body: ByteBuffer(bytes: bytes))
    }
}
