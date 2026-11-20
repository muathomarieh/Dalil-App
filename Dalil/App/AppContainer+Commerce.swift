//
//  AppContainer+Commerce.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Supabase

/// The Store's services (docs/API.md §7), built together so they share one cart and one purchase listener.
@MainActor
struct CommerceServices {

  // MARK: - Services
  let store: StoreServiceProtocol
  let cart: CartServiceProtocol
  let orders: OrderServiceProtocol
  let seller: SellerServiceProtocol
  let purchases: PurchaseServiceProtocol

  // MARK: - Factories

  /// Backed by Supabase (PostgREST, RPCs and the `checkout` / `apple-entitlements` Edge Functions).
  static func supabase(client: SupabaseClient, media: StorageMedia, uploads: UploadRepositoryProtocol, appStore: AppStoreClientProtocol) -> CommerceServices {
    make(
      store: SupabaseStoreRepository(client: client, media: media),
      cart: SupabaseCartRepository(client: client, media: media),
      orders: SupabaseOrderRepository(client: client, media: media),
      seller: SupabaseSellerRepository(client: client, media: media),
      entitlements: SupabaseEntitlementRepository(client: client),
      uploads: uploads,
      appStore: appStore
    )
  }

  /// Backed by `InMemoryCommerceStore` (previews, tests, offline fallback).
  static func inMemory(store: InMemoryCommerceStore, uploads: UploadRepositoryProtocol, appStore: AppStoreClientProtocol) -> CommerceServices {
    make(
      store: InMemoryStoreRepository(store: store),
      cart: InMemoryCartRepository(store: store),
      orders: InMemoryOrderRepository(store: store),
      seller: InMemorySellerRepository(store: store),
      entitlements: InMemoryEntitlementRepository(store: store),
      uploads: uploads,
      appStore: appStore
    )
  }

  private static func make(store: StoreRepositoryProtocol,
                           cart: CartRepositoryProtocol,
                           orders: OrderRepositoryProtocol,
                           seller: SellerRepositoryProtocol,
                           entitlements: EntitlementRepositoryProtocol,
                           uploads: UploadRepositoryProtocol,
                           appStore: AppStoreClientProtocol) -> CommerceServices {
    let purchases = PurchaseService(appStore: appStore, entitlements: entitlements)
    /// Listen for App Store transactions from launch so renewals / Ask to Buy are never missed.
    purchases.start()
    return CommerceServices(
      store: StoreService(repository: store),
      cart: CartService(repository: cart),
      orders: OrderService(repository: orders, cart: cart),
      seller: SellerService(repository: seller, uploads: uploads),
      purchases: purchases
    )
  }
}

// MARK: - Store ViewModel Factories

extension AppContainer {

  func makeStoreViewModel() -> StoreViewModel {
    StoreViewModel(storeService: commerce.store, cartService: commerce.cart, purchaseService: commerce.purchases)
  }

  func makeProductDetailViewModel(productId: String) -> ProductDetailViewModel {
    ProductDetailViewModel(
      productId: productId,
      storeService: commerce.store,
      cartService: commerce.cart,
      purchaseService: commerce.purchases,
      placeService: placeService
    )
  }

  func makeSellerStorefrontViewModel(sellerId: String) -> SellerStorefrontViewModel {
    SellerStorefrontViewModel(sellerId: sellerId, storeService: commerce.store)
  }

  func makeCartViewModel() -> CartViewModel {
    CartViewModel(cartService: commerce.cart, storeService: commerce.store)
  }

  func makeCheckoutViewModel(defaultFullName: String? = nil) -> CheckoutViewModel {
    CheckoutViewModel(cartService: commerce.cart, orderService: commerce.orders, defaultFullName: defaultFullName)
  }

  func makeOrdersViewModel() -> OrdersViewModel {
    OrdersViewModel(orderService: commerce.orders)
  }

  func makeOrderDetailViewModel(orderId: String) -> OrderDetailViewModel {
    OrderDetailViewModel(orderId: orderId, orderService: commerce.orders)
  }

  // MARK: - Seller

  func makeSellerHubViewModel() -> SellerHubViewModel {
    SellerHubViewModel(sellerService: commerce.seller)
  }

  func makeProductEditorViewModel(productId: String?) -> ProductEditorViewModel {
    ProductEditorViewModel(productId: productId, sellerService: commerce.seller, storeService: commerce.store)
  }

  func makeSellerOrdersViewModel() -> SellerOrdersViewModel {
    SellerOrdersViewModel(sellerService: commerce.seller)
  }
}
