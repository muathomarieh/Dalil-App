//
//  ARSectionView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct ARSectionView: View {
  
    // MARK: - Properties
    var onStart: () -> Void = {}
  
    // MARK: - Body
    var body: some View {
      VStack(alignment: .leading, spacing: 30) {
        
        Text("Step Back in Time")
          .font(.title2)
          .fontWeight(.bold)
          .foregroundStyle(.primary)
        Text("Experience the Nabataean empire in its glory days. Explore the ruins, learn about their history, and discover the secrets of the past.")
          .foregroundStyle(.secondary)
        
        Spacer()
          
        Button(action: onStart) {
          HStack {
            Image(.augmentedReality)
              .resizable()
              .renderingMode(.template)
              .frame(width: 24, height: 24)

            Text("Start AR Experience")
          }
        }
        .buttonStyle(RoundedGradientButtonStyle())

      }
      .padding(.top, 30)
    }
}

#Preview {
    ARSectionView()
}
