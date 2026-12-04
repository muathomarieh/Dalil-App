//
//  AddressForm.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Shipping address fields with inline validation. Delivery is within Jordan in v1.
struct AddressForm: View {

  // MARK: - Properties
  @Binding var address: Address
  let issues: [AddressField: String]

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      StoreFormField(label: "Full name", placeholder: "Recipient's name", text: $address.fullName,
                     error: issues[.fullName], contentType: .name, capitalization: .words)
      StoreFormField(label: "Phone", placeholder: "+962 7X XXX XXXX", text: $address.phone,
                     error: issues[.phone], keyboard: .phonePad, contentType: .telephoneNumber, capitalization: .never)
      StoreFormField(label: "Street address", placeholder: "Building, street", text: $address.line1,
                     error: issues[.line1], contentType: .streetAddressLine1, capitalization: .words)
      StoreFormField(label: "Apartment, floor (optional)", placeholder: "Apt 3, 2nd floor",
                     text: Binding(get: { address.line2 ?? "" }, set: { address.line2 = $0 }),
                     contentType: .streetAddressLine2, capitalization: .words)

      ViewThatFits(in: .horizontal) {
        HStack(alignment: .top, spacing: 12) { cityAndPostal }
        VStack(alignment: .leading, spacing: 16) { cityAndPostal }
      }

      HStack(spacing: 8) {
        Text(verbatim: "🇯🇴").accessibilityHidden(true)
        Text("Delivering within Jordan")
          .font(.subheadline)
          .foregroundStyle(Color.textSecondary)
      }
    }
  }

  @ViewBuilder
  private var cityAndPostal: some View {
    StoreFormPicker(label: "City", selection: $address.city, options: StoreCity.all, title: { $0 }, error: issues[.city])
    StoreFormField(label: "Postal code", placeholder: "11181",
                   text: Binding(get: { address.postalCode ?? "" }, set: { address.postalCode = $0 }),
                   keyboard: .numberPad, contentType: .postalCode, capitalization: .never)
  }
}
