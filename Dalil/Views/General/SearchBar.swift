//
//  SearchBar.swift
//  CPGAA
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct SearchBar: View {
  
  // MARK: - Properties
  @Binding var text: String
  
  // MARK: - Private Properties
  @FocusState private var isFocused: Bool
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 12) {
      Image(systemName: "magnifyingglass")
        .foregroundColor(.gray)
        .font(.system(size: 16))
      
      TextField("Search cities or heritage sites...", text: $text)
        .focused($isFocused)
        .autocorrectionDisabled()
      
      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundColor(.gray)
            .font(.system(size: 16))
        }
      }
    }
    .padding()
    .background(
      RoundedRectangle(cornerRadius: 12)
        .fill(Color(.systemGray6))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 4)
    )
    
  }
}
