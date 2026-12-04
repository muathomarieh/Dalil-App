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
    case loading(LocalizedStringKey = "Loading…")
    case empty(symbol: String, title: LocalizedStringKey, message: LocalizedStringKey)
    case error(message: String)
  }

  // MARK: - Properties
  let kind: Kind
  var actionTitle: LocalizedStringKey? = nil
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
        texts(title: Text(title), message: Text(message))
        actionButton

      case .error(let message):
        illustration("wifi.exclamationmark")
        texts(title: Text("Something went wrong"), message: Text(message))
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

  private func texts(title: Text, message: Text) -> some View {
    VStack(spacing: 8) {
      title
        .font(.storeDisplay(.title3))
        .multilineTextAlignment(.center)
      message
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
