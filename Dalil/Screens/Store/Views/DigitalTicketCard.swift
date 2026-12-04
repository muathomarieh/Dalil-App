//
//  DigitalTicketCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// "Dalil Exclusives" card shaped like an admission ticket: artwork stub, perforation, details.
struct DigitalTicketCard: View {

  // MARK: - Properties
  let product: Product
  let price: String?
  let isOwned: Bool

  @ScaledMetric(relativeTo: .headline) private var width: CGFloat = 230
  private let artHeight: CGFloat = 132

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      StoreImage(source: product.coverImage, symbolScale: 0.42)
        .frame(height: artHeight)
        .overlay(alignment: .topTrailing) {
          if isOwned {
            OwnedBadge().padding(10)
          }
        }

      perforation

      VStack(alignment: .leading, spacing: 6) {
        Eyebrow(verbatim: product.category.title, color: Color.textSecondary)
        Text(product.title)
          .font(.headline)
          .foregroundStyle(.primary)
          .lineLimit(2, reservesSpace: true)
          .multilineTextAlignment(.leading)

        HStack {
          if isOwned {
            Label("In your library", systemImage: "checkmark")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.green)
          } else {
            Text(priceText)
              .font(.subheadline.weight(.bold).monospacedDigit())
              .foregroundStyle(Color.accentBrand)
          }
          Spacer()
          Image(systemName: "chevron.forward")
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.textSecondary)
        }
      }
      .padding(14)
    }
    .frame(width: min(width, 320))
    .background {
      // Lifted surface with a faint coral wash so the ticket stands out from the screen background.
      Color.mediumSlate
        .overlay(Color.accentBrand.opacity(0.06))
    }
    .clipShape(TicketShape(notchY: artHeight, notchRadius: 10))
    .overlay(
      TicketShape(notchY: artHeight, notchRadius: 10)
        .stroke(Color.accentBrand.opacity(0.35), lineWidth: 1.5)
    )
    .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(product.title), \(product.category.title), \(isOwned ? String(localized: "Owned") : priceText)")
    .accessibilityAddTraits(.isButton)
  }

  private var perforation: some View {
    Line()
      .stroke(Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
      .frame(height: 1)
      .padding(.horizontal, 16)
  }

  private var priceText: String {
    let base = price ?? product.price.formatted()
    return product.isSubscription ? String(localized: "\(base) / month") : base
  }
}

/// Rounded rectangle with semicircular notches on both sides at `notchY`.
struct TicketShape: Shape {
  let notchY: CGFloat
  let notchRadius: CGFloat
  var cornerRadius: CGFloat = 20

  func path(in rect: CGRect) -> Path {
    var path = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
    let left = Path(ellipseIn: CGRect(x: rect.minX - notchRadius, y: notchY - notchRadius, width: notchRadius * 2, height: notchRadius * 2))
    let right = Path(ellipseIn: CGRect(x: rect.maxX - notchRadius, y: notchY - notchRadius, width: notchRadius * 2, height: notchRadius * 2))
    path = path.subtracting(left).subtracting(right)
    return path
  }
}

private struct Line: Shape {
  func path(in rect: CGRect) -> Path {
    Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.midY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
    }
  }
}

// MARK: - Previews
#Preview {
  HStack {
    DigitalTicketCard(product: CommerceSampleData.products.last { $0.isDigital }!, price: "$4.99", isOwned: false)
    DigitalTicketCard(product: CommerceSampleData.products.first { $0.isDigital }!, price: nil, isOwned: true)
  }
  .padding()
  .background(Color.appBackground)
}
