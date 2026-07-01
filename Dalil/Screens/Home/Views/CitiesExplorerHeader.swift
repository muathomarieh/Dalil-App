//
//  CitiesExplorerHeader.swift
//  CPGAA
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct CitiesExplorerHeader: View {
  
  @Environment(\.colorScheme) var colorScheme: ColorScheme
  
  // MARK: - Body
  var body: some View {
    
    ZStack(alignment: .bottomLeading) {
      
      // Background Image
      Image(.gateForPetra)
        .resizable()
        .frame(maxWidth: .infinity)
      
      if colorScheme == .dark {
        LinearGradient(
          colors: [
            .clear,
            .clear,
            .black.opacity(0.3),
            .black.opacity(0.6),
            .darkSlate.opacity(0.9),
            .darkSlate
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      } else {
        LinearGradient(
          colors: [
            .clear,
            .clear,
            .black.opacity(0.3),
            .black.opacity(0.6),
            .black.opacity(0.9),
            .darkSlate
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      }
      
      // Header Content
      VStack(alignment: .leading, spacing: 16) {
        // Brand Badge
        //        HStack(spacing: 12) {
        //          Image(.siq)
        //            .resizable()
        //            .scaledToFill()
        //            .frame(width: 32, height: 32)
        //            .clipShape(Circle())
        //
        //          Text("TRAVELER TALES")
        //            .font(.caption)
        //            .fontWeight(.bold)
        //            .tracking(2)
        //            .textCase(.uppercase)
        //            .foregroundColor(.white)
        //        }
        
        // Title
        HStack(spacing: 4) {
          Text("Explore the")
            .foregroundStyle(.white)
          Text("Kingdom")
            .foregroundStyle(.orangePrime)
        }
        .font(.title)
        .fontWeight(.bold)
        
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 60)
      .frame(maxWidth: .infinity, alignment: .leading)
      
    }
    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    .frame(height: 200)
  }
}

#Preview {
  CitiesExplorerHeader()
}
