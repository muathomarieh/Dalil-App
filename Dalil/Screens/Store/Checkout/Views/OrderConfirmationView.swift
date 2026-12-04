//
//  OrderConfirmationView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Success state after payment: animated seal, order number and next steps.
struct OrderConfirmationView: View {

  // MARK: - Properties
  let order: Order
  let onViewOrder: () -> Void
  let onContinue: () -> Void

  @State private var appeared = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(spacing: 28) {
        ZStack {
          ForEach(0..<3) { ring in
            Circle()
              .strokeBorder(LinearGradient.coral.opacity(0.35 - Double(ring) * 0.1), lineWidth: 1.5)
              .frame(width: 140 + CGFloat(ring) * 44, height: 140 + CGFloat(ring) * 44)
              .scaleEffect(appeared ? 1 : 0.6)
              .opacity(appeared ? 1 : 0)
              .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.7).delay(0.1 + Double(ring) * 0.08), value: appeared)
          }
          Circle()
            .fill(LinearGradient.coral)
            .frame(width: 120, height: 120)
            .shadow(color: Color.primaryGradientEnd.opacity(0.45), radius: 24, y: 10)
            .scaleEffect(appeared ? 1 : 0.3)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.6), value: appeared)
          Image(systemName: "checkmark")
            .font(.system(size: 52, weight: .bold))
            .foregroundStyle(.white)
            .symbolEffect(.bounce, value: appeared)
            .opacity(appeared ? 1 : 0)
        }
        .frame(height: 240)
        .accessibilityHidden(true)

        VStack(spacing: 10) {
          Eyebrow(text: "Order \(order.number)")
          Text("Shukran! Your order is confirmed")
            .font(.storeDisplay(.title, weight: .bold))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
          Text(message)
            .font(.subheadline)
            .foregroundStyle(Color.textSecondary)
            .multilineTextAlignment(.center)
        }

        VStack(spacing: 12) {
          row("Items", "\(order.itemCount)")
          row("Delivery", order.shipping.isZero ? String(localized: "None") : order.shipping.formatted())
          Divider()
          row("Total paid", order.total.formatted(), emphasized: true)
        }
        .padding(18)
        .storeCard(cornerRadius: 20)

        VStack(spacing: 12) {
          Button("View order", action: onViewOrder)
            .buttonStyle(StoreCTAButtonStyle())
          Button("Continue shopping", action: onContinue)
            .buttonStyle(StoreCTAButtonStyle(prominent: false))
        }
      }
      .padding(24)
      .frame(maxWidth: 520)
      .frame(maxWidth: .infinity)
    }
    .onAppear { appeared = true }
    .sensoryFeedback(.success, trigger: appeared) { _, new in new }
  }

  private var message: String {
    order.shippingAddress == nil
      ? String(localized: "Your hosts have been notified. You'll find your booking under My orders.")
      : String(localized: "The makers are packing your pieces. We'll let you know when they ship.")
  }

  private func row(_ title: LocalizedStringKey, _ value: String, emphasized: Bool = false) -> some View {
    HStack {
      Text(title).font(emphasized ? .headline : .subheadline)
      Spacer()
      Text(value).font(emphasized ? .headline.monospacedDigit() : .subheadline.monospacedDigit())
    }
    .accessibilityElement(children: .combine)
  }
}
