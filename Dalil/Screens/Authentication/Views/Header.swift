//
//  Header.swift
//  Dalil
//
//  Created by Muath Omarieh on 28/01/2026.
//

import SwiftUI

/// App mark at the top of the authentication screen.
struct Header: View {

  // MARK: - Body
  var body: some View {
    Image(.dalilCompassMark)
      .resizable()
      .frame(width: 90, height: 90)
      .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
      .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
      .padding(.top, Spacing.xxxl)
      .accessibilityHidden(true)
  }
}

// MARK: - Previews
#Preview {
  Header()
}
