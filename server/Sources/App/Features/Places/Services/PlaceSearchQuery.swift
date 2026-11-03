import Foundation

/// Turns free user input into a safe prefix-matching `tsquery`, e.g. `"pet ros"` → `pet:* & ros:*`.
///
/// Only letters and digits survive, so the result can never contain tsquery operators.
enum PlaceSearchQuery {
    static let maxTerms = 8

    static func tsquery(from input: String) -> String? {
        let terms = input
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .prefix(maxTerms)
            .map { "\($0):*" }
        return terms.isEmpty ? nil : terms.joined(separator: " & ")
    }
}
