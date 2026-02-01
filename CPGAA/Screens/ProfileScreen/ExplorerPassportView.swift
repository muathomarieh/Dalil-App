//
//  RoleSelectionScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

struct ProfileView: View {
  @Environment(\.colorScheme) var colorScheme
  
  // MARK: - Body
  var body: some View {
    ZStack {
      
      LinearGradient.backgroundGradient.ignoresSafeArea()
      
      ScrollView {
        VStack(spacing: 0) {
          HStack {
            Spacer()
            Button(action: {}) {
              Image(systemName: "gearshape.fill")
                .font(.system(size: 24))
                .foregroundStyle(.font)
            }
            .padding(.trailing, 24)
            .padding(.top, 16)
          }
          
          ProfileImage(imageUrl: nil, level: 10, diameter: 130)
          
          /// Name
          Text("Alex Explorer")
            .font(.system(size: 28, weight: .semibold))
            .foregroundColor(Color.font)
            .padding(.top, 25)
          
          /// Bio Quote
          Text("\"Chasing sunsets over Petra and counting stars in Wadi Rum. Collecting stories, one ruin at a time.\"")
            .font(.system(size: 16, weight: .regular))
            .italic()
            .foregroundColor(.secondaryText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .padding(.top, 16)
          
          /// Collected Stamps Card
          CollectedStampsCard()
            .padding(.horizontal, 16)
            .padding(.top, 32)
          
          /// Level Progress Card
          LevelProgressCard()
            .padding(.horizontal, 16)
            .padding(.top, 16)
          
          Spacer()
          
        }
        .padding(.bottom, 20)
      }
      .scrollIndicators(.hidden)
    }
  }
}

// MARK: - Preview
#Preview("Dark Mode") {
  ProfileView()
    .preferredColorScheme(.dark)
}

#Preview("Light Mode") {
  ProfileView()
    .preferredColorScheme(.light)
}

