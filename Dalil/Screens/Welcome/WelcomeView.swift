//
//  WelcomeView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct WelcomeView: View {
  
  // MARK: - Private Properties
  @Environment(AppContainer.self) private var container
  @State private var userType: UserType?
  
  // MARK: - Body
  var body: some View {
    
    ZStack {
      
      ImageBackGroundView(image: .gateForPetra)
      LinearGradient.gradientOverlay.ignoresSafeArea()
      
      VStack(spacing: 0) {
        Spacer(minLength: 64) // Top padding
        
        VStack(spacing: 24) {
          Circle()
            .fill(.button)
            .frame(width: 64, height: 64)
            .shadow(color: Color.orangePrime.opacity(0.3), radius: 8)
            .overlay(
              Image(systemName: "location.north.circle.fill")
                .font(.system(size: 32))
                .foregroundColor(.white)
            )
          
          VStack(spacing: 8) {
            Text("Dalil")
              .font(.system(size: 24))
              .fontWeight(.bold)
              .italic()
              .tracking(2)
              .textCase(.uppercase)
              .foregroundColor(.white)
            
            Rectangle()
              .fill(Color.orangePrime)
              .frame(width: 48, height: 2)
          }
        }
        .padding(.bottom, 40)
        
        Spacer()
        
        VStack(alignment: .leading, spacing: 24) {
          Text("""
               Experience
               the Story
               """)
          .font(.largeTitle.bold())
          .fontWeight(.semibold)
          .foregroundColor(.white)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
          
          Text("Discover the living heritage and untold narratives of local communities. Journey through history like a local, not just a visitor.")
            .font(.system(size: 18, weight: .light))
            .foregroundColor(.white.opacity(0.9))
            .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 48)
        
        VStack(spacing: 16) {
          Button {
            userType = .Traveler
          } label: {
            HStack {
              Text("Sign in as Traveler")
              Image(systemName: "arrow.right")
            }
          }
          .buttonStyle(RoundedGradientButtonStyle())
          
          Button {
            userType = .Business
          } label: {
            HStack {
              Text("Sign in as Business")
              Image(systemName: "arrow.right")
            }
          }
          .buttonStyle(RoundedGradientButtonStyle())
        }
        
        Spacer(minLength: 48)
        
      }
      .padding(.horizontal, 32)
    }
    .fullScreenCover(item: $userType) { userType in
      AuthenticationScreen(viewModel: container.makeAuthViewModel(selectedUserType: userType))
    }
    
  }
}

// MARK: - Previews
#Preview {
  WelcomeView()
    .previewEnvironment()
}
