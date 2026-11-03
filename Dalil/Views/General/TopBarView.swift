//
//  TopBarView.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

struct TopBarView: View {

  // MARK: - Properties
  let userImageUrl: String?
  var hasNotifications: Bool = false
  @Binding var isSearching: Bool
  var searchAnimation: Namespace.ID? = nil
  /// The bell is only shown when there is somewhere to go.
  var onNotificationTap: (() -> Void)? = nil
  var onProfileTap: (() -> Void)? = nil

  // MARK: - Private Properties
  @Namespace private var fallbackNamespace

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.xs) {
      Spacer()

      if !isSearching {
        Button {
          withAnimation(.easeInOut) { isSearching = true }
        } label: {
          Image(systemName: "magnifyingglass")
            .font(.title2)
            .foregroundStyle(Color.textPrimary)
            .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
        }
        .matchedGeometryEffect(id: "SearchBar", in: searchAnimation ?? fallbackNamespace)
        .accessibilityLabel("Search")
      }

      if let onNotificationTap {
        Button(action: onNotificationTap) {
          Image(systemName: "bell.fill")
            .font(.title2)
            .foregroundStyle(Color.textPrimary)
            .overlay(alignment: .topTrailing) {
              if hasNotifications {
                Circle()
                  .fill(.red)
                  .frame(width: 10, height: 10)
                  .offset(x: 4, y: -4)
              }
            }
            .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
        }
        .accessibilityLabel(hasNotifications ? "Notifications, new" : "Notifications")
      }

      Button {
        onProfileTap?()
      } label: {
        ProfileImage(imageUrl: userImageUrl, diameter: Layout.minTapTarget)
      }
      .accessibilityLabel("Profile")
    }
    .padding(.horizontal, Spacing.screen)
    .padding(.vertical, Spacing.sm)
  }
}

// MARK: - Preview
#Preview {
  VStack {
    TopBarView(userImageUrl: nil, hasNotifications: true, isSearching: .constant(false), onNotificationTap: {})
    Spacer()
  }
  .background(Color.appBackground)
}
