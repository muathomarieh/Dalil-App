//
//  TopBarView.swift
//  CPGAA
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
  @Namespace var searchAnimationNamespace
  var onNotificationTap: (() -> Void)? = nil
  var onProfileTap: (() -> Void)? = nil
  
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 16) {
      
//      HStack(spacing: 12) {
//        Image(systemName: "book.pages.fill")
//          .font(.system(size: 28, weight: .semibold))
//          .foregroundColor(.orange)
//        
//        Text("Traveler Tales")
//          .font(.system(size: 22, weight: .semibold))
//          .foregroundColor(.primary)
//      }
      
      Spacer()
      
      if !isSearching {
        Button {
          withAnimation(.easeInOut) {
            isSearching = true
          }
        } label: {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 24))
            .foregroundColor(.font)
            .frame(width: 44, height: 44)
        }
        .matchedGeometryEffect(id: "SearchBar", in: searchAnimation ?? searchAnimationNamespace)
      }
      
      Button {
        onNotificationTap?()
      } label: {
        ZStack(alignment: .topTrailing) {
          Image(systemName: "bell.fill")
            .font(.system(size: 24))
            .foregroundColor(.font)
          
          /// Red notification dot
          if hasNotifications {
            Circle()
              .fill(.red)
              .frame(width: 10, height: 10)
              .offset(x: 4, y: -4)
          }
        }
        .frame(width: 44, height: 44)
      }
      
      Button {
        onProfileTap?()
      } label: {
        ProfileImage(
          imageUrl: userImageUrl,
          level: nil,
          diameter: 44
        )
      }
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
    //.background(Color.secondaryBackground)
  }
  
}

// MARK: - Preview
#Preview {
  VStack {
    TopBarView(
      userImageUrl: "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&h=400&fit=crop",
      hasNotifications: true, isSearching: .constant(false)
    )
    
    Spacer()
  }
  .background(Color(white: 0.95))
}
