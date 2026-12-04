//
//  ContractFixtures.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// camelCase API JSON captured from the Vapor server, which the Store RPCs (`my_order`,
/// `seller_orders`, `seller_stats`) and Edge Functions (`checkout`, `apple-entitlements`) reproduce
/// key for key (`supabase/migrations/20261120001040_store_orders.sql` JSON builders).
/// `ContractTests` decodes each with the app's DTOs. Re-capture from the local Supabase stack when they change.
nonisolated enum ContractFixtures {
  /// `CheckoutResponseDTO`
  static let checkoutResponse = Data(##"""
{
 "payment": {
  "clientSecret": "mock_55b518d5-1756-40af-b240-f443bf4c14f5",
  "provider": "mock",
  "status": "requiresAction"
 },
 "order": {
  "shippingAddress": {
   "country": "JO",
   "city": "Amman",
   "line1": "Rainbow St",
   "fullName": "C T",
   "phone": "+962790000000"
  },
  "totalMinor": 20500,
  "updatedAt": "2026-11-03T15:56:58Z",
  "shippingMinor": 2500,
  "refundPendingMinor": 0,
  "items": [
   {
    "sellerId": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "imageURL": "petra-treasury-camels",
    "unitPriceMinor": 18000,
    "title": "Bedouin Coffee Set",
    "quantity": 1,
    "productId": "2cb24a3a-821d-453c-b8fc-ba016dc1d440"
   }
  ],
  "id": "55b518d5-1756-40af-b240-f443bf4c14f5",
  "currency": "JOD",
  "subtotalMinor": 18000,
  "status": "pendingPayment",
  "createdAt": "2026-11-03T15:56:58Z"
 }
}
"""##.utf8)

  /// `OrderDTO`
  static let order = Data(##"""
{
 "shippingAddress": {
  "country": "JO",
  "city": "Amman",
  "line1": "Rainbow St",
  "fullName": "C T",
  "phone": "+962790000000"
 },
 "totalMinor": 20500,
 "updatedAt": "2026-11-03T15:56:58Z",
 "shippingMinor": 2500,
 "refundPendingMinor": 0,
 "items": [
  {
   "unitPriceMinor": 18000,
   "sellerId": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
   "productId": "2cb24a3a-821d-453c-b8fc-ba016dc1d440",
   "title": "Bedouin Coffee Set",
   "imageURL": "petra-treasury-camels",
   "quantity": 1
  }
 ],
 "id": "55b518d5-1756-40af-b240-f443bf4c14f5",
 "currency": "JOD",
 "subtotalMinor": 18000,
 "status": "paid",
 "createdAt": "2026-11-03T15:56:58Z"
}
"""##.utf8)

  /// `[EntitlementDTO]`
  static let entitlements = Data(##"""
[]
"""##.utf8)

  /// `APIErrorBody`
  static let errorBody = Data(##"""
{
 "error": true,
 "reason": "Product not found.",
 "code": "not_found"
}
"""##.utf8)

  /// `SellerStatsDTO`
  static let sellerStats = Data(##"""
{
 "openOrders": 1,
 "currency": "JOD",
 "activeProducts": 4,
 "inactiveProducts": 0,
 "revenueThisMonthMinor": 35000
}
"""##.utf8)

  /// `PageDTO<SellerOrderDTO>`
  static let sellerOrdersPage = Data(##"""
{
 "items": [
  {
   "trackingNumber": "ARX-1",
   "shippingAddress": {
    "fullName": "Demo",
    "line1": "Rainbow St",
    "city": "Amman",
    "country": "JO",
    "phone": "+962790000000"
   },
   "updatedAt": "2026-11-03T14:52:42Z",
   "items": [
    {
     "title": "Nabataean Sun Pendant",
     "productId": "7260a1fe-2e7c-4546-8285-e6d75dbafe87",
     "quantity": 1,
     "sellerId": "db43f9ba-d2de-414a-9006-611fe001458a",
     "unitPriceMinor": 35000,
     "imageURL": "petra-treasury-camels"
    }
   ],
   "id": "7dd02541-372d-49b2-b4de-2f20f88c0827",
   "status": "shipped",
   "refundStatus": "none",
   "currency": "JOD",
   "orderId": "d5ffe107-433d-4c08-aaa1-75437dde0010",
   "buyer": {
    "level": 1,
    "id": "f34a1987-0eb4-4543-bb1c-cfac03f76455",
    "displayName": "Demo Traveler"
   },
   "subtotalMinor": 35000,
   "createdAt": "2026-11-03T14:52:42Z"
  }
 ]
}
"""##.utf8)
}
