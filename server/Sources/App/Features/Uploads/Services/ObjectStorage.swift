import Vapor

/// Storage backend for user media. Selected by `STORAGE_DRIVER`.
protocol ObjectStorage: Sendable {
    /// Creates a short-lived ticket allowing `userID` to PUT exactly one object at `key`.
    func makeUploadTicket(for key: UploadKey, userID: UUID) throws -> UploadTicket
}

/// Only URLs that point into Dalil's own media space may be stored on users / posts.
struct MediaURLPolicy: Sendable {
    let mediaBaseURL: String

    init(config: AppConfig) {
        self.mediaBaseURL = config.mediaBaseURL
    }

    func validate(_ url: String, field: String) throws {
        let prefix = mediaBaseURL + "/"
        guard url.hasPrefix(prefix),
              UploadKey(String(url.dropFirst(prefix.count))) != nil
        else {
            throw APIError.validation("\(field) must be a URL returned by POST /v1/uploads.")
        }
    }
}

extension Application {
    private struct ObjectStorageKey: StorageKey {
        typealias Value = any ObjectStorage
    }

    var objectStorage: any ObjectStorage {
        get {
            guard let storage = storage[ObjectStorageKey.self] else {
                fatalError("Object storage not configured; call configure(_:) first")
            }
            return storage
        }
        set { storage[ObjectStorageKey.self] = newValue }
    }
}
