//
//  File.swift
//  CPGAA
//
//  Created by Muath Omarieh on 28/01/2026.
//

import SwiftUI

struct AuthenticationStateView: View {
  
  // MARK: - Properties
  @Binding var selectedState: AuthenticationState
  
  // MARK: - Private Properties
  @Namespace private var animation
  
  // MARK: - Body
  
  var body: some View {
    HStack(spacing: 0) {
      ForEach(AuthenticationState.allCases) { state in
        ZStack {
          if state == selectedState {
            RoundedRectangle(cornerRadius: 16)
              .glassEffect(in: RoundedRectangle(cornerRadius: 16))
              .matchedGeometryEffect(id: "State", in: animation)
          }
          Text(state.rawValue)
            .font(.subheadline)
            .fontWeight(.bold)
            .foregroundStyle(state == selectedState ? Color.primary : Color.secondary)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity)
        .onTapGesture {
          withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            selectedState = state
          }
        }
      }
    }
    .padding(6)
    .background(
      RoundedRectangle(cornerRadius: 20)
        .foregroundStyle(.secondary)
        .glassEffect(in: RoundedRectangle(cornerRadius: 20))
    )
    .padding(.horizontal, 20)
    .frame(height: 55)
    
  }
}

enum AuthenticationState: String, CaseIterable, Identifiable {
  case Traveler
  case Business
  var id: String { rawValue }
}

#Preview {
  AuthenticationStateView(selectedState: .constant(.Business))
}
