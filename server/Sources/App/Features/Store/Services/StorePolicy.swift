import Fluent
import Vapor

/// Business rules for the marketplace that are not part of the wire contract.
enum StorePolicy {
    /// Currencies sellers may list in, with the flat shipping fee (minor units) charged once per
    /// seller whose slice contains physical goods. Experiences never ship.
    static let shippingFeePerSeller: [String: Int64] = [
        "JOD": 2_500, // 2.500 JOD
        "USD": 350,
        "EUR": 350,
    ]

    /// API.md §0 default currency.
    static let defaultCurrency = "JOD"

    static var supportedCurrencies: [String] { shippingFeePerSeller.keys.sorted() }

    static func normalizedCurrency(_ raw: String) throws -> String {
        let currency = raw.trimmingCharacters(in: .whitespaces).uppercased()
        guard shippingFeePerSeller[currency] != nil else {
            throw APIError.validation("currency must be one of \(supportedCurrencies.joined(separator: ", ")).")
        }
        return currency
    }

    static func shipping(currency: String, physicalSellerCount: Int) -> Int64 {
        (shippingFeePerSeller[currency] ?? 0) * Int64(physicalSellerCount)
    }

    /// Trims every field and enforces sane lengths; `country` must be ISO-3166 alpha-2.
    static func normalized(_ address: Address) throws -> Address {
        func required(_ value: String, _ field: String, max: Int) throws -> String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= max else {
                throw APIError.validation("shippingAddress.\(field) is required (max \(max) characters).")
            }
            return trimmed
        }
        func optional(_ value: String?, _ field: String, max: Int) throws -> String? {
            guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
            guard trimmed.count <= max else {
                throw APIError.validation("shippingAddress.\(field) must be at most \(max) characters.")
            }
            return trimmed
        }
        let country = address.country.trimmingCharacters(in: .whitespaces).uppercased()
        guard country.count == 2, country.unicodeScalars.allSatisfy({ ("A"..."Z").contains($0) }) else {
            throw APIError.validation("shippingAddress.country must be an ISO-3166 alpha-2 code, e.g. JO.")
        }
        return Address(
            fullName: try required(address.fullName, "fullName", max: 100),
            phone: try required(address.phone, "phone", max: 30),
            line1: try required(address.line1, "line1", max: 200),
            line2: try optional(address.line2, "line2", max: 200),
            city: try required(address.city, "city", max: 100),
            country: country,
            postalCode: try optional(address.postalCode, "postalCode", max: 20)
        )
    }
}

extension Request {
    /// The caller's user row, which must be a Business account (API.md §7.3 → 403 otherwise).
    /// Checked against the database, not the token's `role`, so a changed account type applies at once.
    func requireBusinessUser() async throws -> User {
        let user = try await currentUser()
        guard user.userType == .business else {
            throw APIError.forbidden("Only Business accounts can sell on Dalil.")
        }
        return user
    }

    /// The caller's seller profile; 404 until `PUT /me/seller` has been called.
    func requireSellerProfile() async throws -> SellerProfile {
        let user = try await requireBusinessUser()
        guard let profile = try await SellerProfile.query(on: db)
            .filter(\.$user.$id == (try user.requireID()))
            .first()
        else {
            throw APIError.notFound("Create your seller profile first (PUT /v1/me/seller).")
        }
        return profile
    }

    func uuidParameter(_ name: String, notFound: String) throws -> UUID {
        guard let id = parameters.get(name, as: UUID.self) else { throw APIError.notFound(notFound) }
        return id
    }
}
