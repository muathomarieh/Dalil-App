//
//  CommerceFixtures.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
@testable import Dalil

/// §7 Store JSON exactly as docs/API.md describes it (nil fields omitted, like the server).
enum CommerceFixtures {

  static func product(id: String = "6f1c2b7e-0a8d-4e55-9a51-6f2d1c3b9a01", kind: String = "physical",
                      category: String = "crafts", priceMinor: Int = 38_500, stock: Int? = 7) -> String {
    let stockField = stock.map { #""stock": \#($0),"# } ?? ""
    return """
    {
      "id": "\(id)", "kind": "\(kind)", "category": "\(category)", "title": "Nabataean Sun Pendant",
      "description": "Sterling silver", "priceMinor": \(priceMinor), "currency": "JOD",
      "imageURLs": ["https://cdn.dalil.app/p.jpg"],
      "seller": { "id": "a1b2c3d4-0000-4000-8000-000000000001", "storeName": "Nabataean Silver House", "isVerified": true },
      \(stockField)
      "city": "Petra", "rating": 4.9, "reviewCount": 86, "isActive": true, "isOwned": false,
      "createdAt": "2026-11-01T08:00:00Z", "updatedAt": "2026-11-01T08:00:00.5Z"
    }
    """
  }

  static let digitalProduct = """
  {
    "id": "d1d1d1d1-0000-4000-8000-000000000009", "kind": "digital", "category": "arTours", "title": "Petra Premium AR Tour",
    "description": "AR", "priceMinor": 4990, "currency": "JOD", "imageURLs": [],
    "appStoreProductId": "com.dalil.ar.petra.premium", "placeId": "petra",
    "rating": 4.9, "reviewCount": 1204, "isActive": true, "isOwned": true,
    "createdAt": "2026-11-01T08:00:00Z", "updatedAt": "2026-11-01T08:00:00Z"
  }
  """

  static func cart(quantity: Int) -> String {
    """
    { "items": [{ "product": \(product()), "quantity": \(quantity) }],
      "subtotalMinor": \(38_500 * quantity), "currency": "JOD", "itemCount": \(quantity) }
    """
  }

  static let order = """
  {
    "id": "9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12",
    "items": [
      { "productId": "6f1c2b7e-0a8d-4e55-9a51-6f2d1c3b9a01", "title": "Nabataean Sun Pendant", "imageURL": "https://cdn.dalil.app/p.jpg",
        "unitPriceMinor": 38500, "quantity": 1, "sellerId": "a1b2c3d4-0000-4000-8000-000000000001" },
      { "title": "Deleted item", "unitPriceMinor": 1000, "quantity": 2 }
    ],
    "subtotalMinor": 40500, "shippingMinor": 2500, "totalMinor": 43000, "currency": "JOD", "status": "pendingPayment",
    "refundPendingMinor": 0,
    "shippingAddress": { "fullName": "Sara", "phone": "+962790000000", "line1": "Rainbow St", "city": "Amman", "country": "JO" },
    "createdAt": "2026-11-03T10:15:00Z", "updatedAt": "2026-11-03T10:15:00Z"
  }
  """

  static let sellerOrder = """
  {
    "id": "5e5e5e5e-0000-4000-8000-000000000003", "orderId": "9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12",
    "buyer": { "id": "8b1e6a52-0d0c-4a43-9a3f-1f6f0d6f2a10", "displayName": "Sara", "level": 4 },
    "items": [], "subtotalMinor": 38500, "currency": "JOD", "status": "shipped", "refundStatus": "none", "trackingNumber": "JO-1",
    "createdAt": "2026-11-03T10:15:00Z", "updatedAt": "2026-11-03T11:15:00Z"
  }
  """

  /// A slice whose buyer deleted their account and whose seller cancelled it after payment.
  static let orphanedSellerOrder = """
  {
    "id": "5e5e5e5e-0000-4000-8000-000000000004", "orderId": "9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12",
    "items": [], "subtotalMinor": 38500, "currency": "JOD", "status": "cancelled", "refundStatus": "required",
    "shippingAddress": { "fullName": "", "phone": "", "line1": "", "city": "Amman", "country": "JO" },
    "createdAt": "2026-11-03T10:15:00Z", "updatedAt": "2026-11-03T11:15:00Z"
  }
  """

  static let address = Address(
    fullName: "Sara Haddad", phone: "+962 79 555 0142", line1: "18 Rainbow Street", line2: nil,
    city: "Amman", country: "JO", postalCode: "11181"
  )
}
