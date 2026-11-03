import Foundation

/// Normalisation rules shared by create and update.
enum PostInput {
    /// Trims, strips a leading `#`, drops empties and case-insensitive duplicates (order kept).
    static func hashtags(_ raw: [String]) throws -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in raw {
            var cleaned = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            while cleaned.hasPrefix("#") { cleaned.removeFirst() }
            guard !cleaned.isEmpty else { continue }
            guard cleaned.count <= PostLimits.maxHashtagLength else {
                throw APIError.validation("Hashtags must be at most \(PostLimits.maxHashtagLength) characters.")
            }
            if seen.insert(cleaned.lowercased()).inserted { result.append(cleaned) }
        }
        return result
    }

    /// `nil` for absent or blank strings.
    static func optionalText(_ raw: String?) -> String? {
        raw?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
    }
}
