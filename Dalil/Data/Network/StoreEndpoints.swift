//
//  StoreEndpoints.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// MARK: - §7 Store
/// docs/API.md §7. Paths are relative to `/v1`.
nonisolated enum StoreEndpoints {

  // MARK: - §7.2 Browse (auth optional: `isOwned` reflects the caller when signed in)
  static let home = Endpoint<StoreHomeDTO>(.get, "/store/home", auth: .optional)
  static let config = Endpoint<StoreConfigDTO>(.get, "/store/config")

  static func products(_ query: ProductQuery, cursor: String?, limit: Int) -> Endpoint<PageDTO<ProductDTO>> {
    Endpoint(
      .get, "/products",
      query: .make([
        ("kind", query.kind?.rawValue),
        ("category", query.category?.rawValue),
        ("sellerId", query.sellerId),
        ("city", query.city),
        ("q", query.text),
        ("sort", query.sort.rawValue)
      ]) + .page(cursor: cursor, limit: limit),
      auth: .optional
    )
  }

  static func product(id: String) -> Endpoint<ProductDTO> {
    Endpoint(.get, "/products/\(id)", auth: .optional)
  }

  static func seller(id: String) -> Endpoint<SellerProfileDTO> {
    Endpoint(.get, "/sellers/\(id)", auth: .optional)
  }

  // MARK: - §7.3 Seller
  static let mySeller = Endpoint<SellerProfileDTO>(.get, "/me/seller", auth: .required)

  static func upsertSeller(_ body: UpsertSellerRequestDTO) -> Endpoint<SellerProfileDTO> {
    Endpoint(.put, "/me/seller", body: body, auth: .required)
  }

  static let sellerStats = Endpoint<SellerStatsDTO>(.get, "/me/seller/stats", auth: .required)

  static func myProducts(cursor: String?, limit: Int) -> Endpoint<PageDTO<ProductDTO>> {
    Endpoint(.get, "/me/seller/products", query: .page(cursor: cursor, limit: limit), auth: .required)
  }

  static func createProduct(_ body: CreateProductRequestDTO) -> Endpoint<ProductDTO> {
    Endpoint(.post, "/me/seller/products", body: body, auth: .required)
  }

  static func updateProduct(id: String, _ body: UpdateProductRequestDTO) -> Endpoint<ProductDTO> {
    Endpoint(.patch, "/me/seller/products/\(id)", body: body, auth: .required)
  }

  static func deleteProduct(id: String) -> Endpoint<EmptyResponse> {
    Endpoint(.delete, "/me/seller/products/\(id)", auth: .required)
  }

  static func sellerOrders(status: String?, cursor: String?, limit: Int) -> Endpoint<PageDTO<SellerOrderDTO>> {
    Endpoint(
      .get, "/me/seller/orders",
      query: .make([("status", status)]) + .page(cursor: cursor, limit: limit),
      auth: .required
    )
  }

  static func updateSellerOrder(orderId: String, _ body: UpdateSellerOrderRequestDTO) -> Endpoint<SellerOrderDTO> {
    Endpoint(.patch, "/me/seller/orders/\(orderId)", body: body, auth: .required)
  }

  // MARK: - §7.4 Cart & Checkout
  static let cart = Endpoint<CartDTO>(.get, "/me/cart", auth: .required)

  static func setCartItem(productId: String, quantity: Int) -> Endpoint<CartDTO> {
    Endpoint(.put, "/me/cart/items/\(productId)", body: SetCartQuantityRequestDTO(quantity: quantity), auth: .required)
  }

  static let clearCart = Endpoint<EmptyResponse>(.delete, "/me/cart", auth: .required)

  static func createOrder(_ body: CreateOrderRequestDTO) -> Endpoint<CheckoutResponseDTO> {
    Endpoint(.post, "/me/orders", body: body, auth: .required)
  }

  static func orders(cursor: String?, limit: Int) -> Endpoint<PageDTO<OrderDTO>> {
    Endpoint(.get, "/me/orders", query: .page(cursor: cursor, limit: limit), auth: .required)
  }

  static func order(id: String) -> Endpoint<OrderDTO> {
    Endpoint(.get, "/me/orders/\(id)", auth: .required)
  }

  static func confirmPayment(orderId: String, providerReference: String?) -> Endpoint<OrderDTO> {
    Endpoint(
      .post, "/me/orders/\(orderId)/confirm-payment",
      body: ConfirmPaymentRequestDTO(providerReference: providerReference),
      auth: .required
    )
  }

  // MARK: - §7.5 Digital purchases
  static func submitAppleTransaction(signedTransaction: String) -> Endpoint<[EntitlementDTO]> {
    Endpoint(
      .post, "/me/entitlements/apple",
      body: AppleTransactionRequestDTO(signedTransaction: signedTransaction),
      auth: .required
    )
  }

  static let entitlements = Endpoint<[EntitlementDTO]>(.get, "/me/entitlements", auth: .required)
}
