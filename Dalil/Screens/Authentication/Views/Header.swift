//
//  Header.swift
//  CPGAA
//
//  Created by Muath Omarieh on 28/01/2026.
//

import SwiftUI

struct Header: View {
  
  // MARK: - Private Properties
  @State private var isPresented: Bool = false
  
  // MARK: - Body
  var body: some View {
    
    VStack(spacing: 12) {
      Image(.siq)
        .resizable()
        .frame(width: 90, height: 90)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
      
//      Text("Traveler Tales")
//        .foregroundStyle(.primary)
//        .font(.system(size: 42, weight: .bold, design: .serif))
//        .italic()
//        .opacity(isPresented ? 1 : 0)
//      
//      Text("COLLECT STORIES, ONE JOURNEY AT A TIME")
//        .font(.system(size: 11, weight: .medium))
//        .foregroundStyle(.secondary)
//        .tracking(1.5)
//        .opacity(isPresented ? 1 : 0)
    }
    .padding(.top, 40)
    .onAppear {
      withAnimation(.easeInOut(duration: 0.5).delay(1)) {
        isPresented.toggle()
      }
    }
    
  }
}

// MARK: - Previews
#Preview {
  Header()
}
