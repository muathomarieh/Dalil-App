//
//  SellerOnboardingForm.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// First-run form for Business users: name the shop, say where it is, tell its story.
struct SellerOnboardingForm: View {

  // MARK: - Properties
  @Binding var draft: SellerProfileDraft
  let issues: [SellerProfileField: String]
  let isSaving: Bool
  let onSubmit: () -> Void

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        VStack(alignment: .leading, spacing: 10) {
          StoreArtwork(palette: .dune, symbol: "storefront.fill", symbolScale: 0.3)
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
          Eyebrow(text: "Sell on Dalil")
          Text("Open your shop in the souq")
            .font(.storeDisplay(.title, weight: .bold))
            .accessibilityAddTraits(.isHeader)
          Text("List handmade goods and real-world experiences for travellers exploring Jordan. Buyers pay through our payment partner; you ship or host.")
            .font(.subheadline)
            .foregroundStyle(Color.textSecondary)
        }

        VStack(alignment: .leading, spacing: 16) {
          StoreFormField(label: "Store name", placeholder: "e.g. Nabataean Silver House", text: $draft.storeName,
                         error: issues[.storeName], capitalization: .words)
          StoreFormPicker(label: "Based in", selection: $draft.city, options: StoreCity.all, title: { $0 }, error: issues[.city])
          StoreFormField(label: "Your story", placeholder: "What you make, how, and who's behind it", text: $draft.bio,
                         error: issues[.bio], axis: .vertical)
        }

        Label("Digital items (AR tours, guides) are sold by Dalil only. You can list physical goods and experiences.", systemImage: "info.circle")
          .font(.caption)
          .foregroundStyle(Color.textSecondary)

        Button(action: onSubmit) {
          if isSaving { ProgressView().tint(.white) } else { Text("Open my store") }
        }
        .buttonStyle(StoreCTAButtonStyle())
        .disabled(isSaving)
      }
      .padding(Spacing.screen)
    }
    .scrollDismissesKeyboard(.interactively)
  }
}
