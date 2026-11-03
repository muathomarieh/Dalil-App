//
//  StoreStateView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Loading, empty and error states for store screens, in Dalil's style.
struct StoreStateView: View {

  enum Kind {
    case loading(String = "Loading…")
    case empty(symbol: String, title: String, message: String)
    case error(message: String)
  }

  // MARK: - Properties
  let kind: Kind
  var actionTitle: String? = nil
  var action: (() -> Void)? = nil

  // MARK: - Body
  var body: some View {
    VStack(spacing: 16) {
      switch kind {
      case .loading(let title):
        ProgressView()
          .controlSize(.large)
          .tint(Color.accentBrand)
        Text(title)
          .font(.subheadline)
          .foregroundStyle(Color.textSecondary)

      case .empty(let symbol, let title, let message):
        illustration(symbol)
        texts(title: title, message: message)
        actionButton

      case .error(let message):
        illustration("wifi.exclamationmark")
        texts(title: "Something went wrong", message: message)
        actionButton
      }
    }
    .frame(maxWidth: 420)
    .padding(32)
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .contain)
  }

  // MARK: - Subviews

  private func illustration(_ symbol: String) -> some View {
    ZStack {
      Circle()
        .fill(LinearGradient.coral.opacity(0.18))
        .frame(width: 112, height: 112)
      Circle()
        .strokeBorder(LinearGradient.coral.opacity(0.5), lineWidth: 1)
        .frame(width: 112, height: 112)
      Image(systemName: symbol)
        .font(.system(size: 44, weight: .regular))
        .foregroundStyle(LinearGradient.coral)
        .symbolEffect(.bounce, options: .nonRepeating)
    }
    .accessibilityHidden(true)
  }

  private func texts(title: String, message: String) -> some View {
    VStack(spacing: 8) {
      Text(title)
        .font(.storeDisplay(.title3))
        .multilineTextAlignment(.center)
      Text(message)
        .font(.subheadline)
        .foregroundStyle(Color.textSecondary)
        .multilineTextAlignment(.center)
    }
  }

  @ViewBuilder
  private var actionButton: some View {
    if let actionTitle, let action {
      Button(actionTitle, action: action)
        .buttonStyle(StoreCTAButtonStyle())
        .frame(maxWidth: 260)
        .padding(.top, 4)
    }
  }
}

// MARK: - Previews
#Preview {
  VStack {
    StoreStateView(kind: .empty(symbol: "bag", title: "Your bag is empty", message: "Find something handmade in Jordan."), actionTitle: "Explore") {}
    StoreStateView(kind: .error(message: "You appear to be offline."), actionTitle: "Try again") {}
  }
  .background(Color.appBackground)
}
