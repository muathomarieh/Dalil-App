import Foundation

enum UploadKind: String, Codable, CaseIterable, Sendable {
    case avatar, post, product
}

enum UploadContentType: String, Codable, CaseIterable, Sendable {
    case jpeg = "image/jpeg"
    case png = "image/png"
    case heic = "image/heic"

    var fileExtension: String {
        switch self {
        case .jpeg: "jpg"
        case .png: "png"
        case .heic: "heic"
        }
    }

    init?(fileExtension: String) {
        guard let match = Self.allCases.first(where: { $0.fileExtension == fileExtension }) else { return nil }
        self = match
    }

    /// Cheap sniffing of the first bytes so a declared type cannot smuggle arbitrary content.
    func matches(_ bytes: [UInt8]) -> Bool {
        switch self {
        case .jpeg:
            return bytes.starts(with: [0xFF, 0xD8, 0xFF])
        case .png:
            return bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        case .heic:
            // ISO-BMFF: 4-byte box size, then "ftyp".
            return bytes.count >= 12 && Array(bytes[4..<8]) == Array("ftyp".utf8)
        }
    }
}

/// Object key format: `<kind>-<uuid>.<ext>` — a single path segment with no user-controlled characters.
struct UploadKey: Sendable, Equatable {
    static let maxBytes = 10 * 1024 * 1024

    let kind: UploadKind
    let id: UUID
    let contentType: UploadContentType

    var value: String { "\(kind.rawValue)-\(id.uuidString.lowercased()).\(contentType.fileExtension)" }

    init(kind: UploadKind, contentType: UploadContentType, id: UUID = UUID()) {
        self.kind = kind
        self.id = id
        self.contentType = contentType
    }

    /// Parses and strictly validates a key coming back from a URL.
    init?(_ raw: String) {
        guard let dash = raw.firstIndex(of: "-"), let dot = raw.lastIndex(of: "."), dash < dot,
              let kind = UploadKind(rawValue: String(raw[..<dash])),
              let id = UUID(uuidString: String(raw[raw.index(after: dash)..<dot])),
              let type = UploadContentType(fileExtension: String(raw[raw.index(after: dot)...]))
        else { return nil }
        self.init(kind: kind, contentType: type, id: id)
        guard value == raw else { return nil }
    }
}
