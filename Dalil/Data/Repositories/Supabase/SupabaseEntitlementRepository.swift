//
//  SupabaseEntitlementRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §7.5: the `apple-entitlements` Edge Function verifies a StoreKit 2 JWS and grants;
/// `active_entitlements` (view, RLS: own rows) lists what the caller owns.
final class SupabaseEntitlementRepository: EntitlementRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - EntitlementRepositoryProtocol

  /// 403 when the transaction's `appAccountToken` is another user, 409 when another account owns it.
  func submitAppleTransaction(signedTransaction: String) async throws -> [Entitlement] {
    try await withDataErrors {
      let dtos: [EntitlementDTO] = try await client.functions.invoke(
        "apple-entitlements",
        options: FunctionInvokeOptions(body: AppleTransactionRequestDTO(signedTransaction: signedTransaction))
      )
      return dtos.map { $0.toDomain() }
    }
  }

  func list() async throws -> [Entitlement] {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      let rows: [EntitlementRowDTO] = try await client.from("active_entitlements").select(EntitlementRowDTO.columns)
        .eq("user_id", value: userId).order("purchased_at").execute().value
      return try rows.map { try $0.toDomain() }
    }
  }
}
