//
//  QuikAccessView.swift
//  Dalil
//
//  Created by Muath Omarieh on 16/02/2026.
//

import SwiftUI

struct QuikAccessView: View {
  
  // MARK: - Properties
  let googleSignIn: () -> Void
  let appleSignIn: () -> Void
  let XSignIn: () -> Void
  
  // MARK: - Body
  var body: some View {
    VStack(spacing: 16) {
      SidedDividedText()
        .textContentType(.oneTimeCode)
      HStack(spacing: 20) {
        
        Button {
          googleSignIn()
        } label: {
          Image(.google)
            .resizable()
        }
        .buttonStyle(CircleButton())
        
        Button {
          appleSignIn()
        } label: {
          Image(.apple1)
            .resizable()
            .renderingMode(.template)
            .foregroundStyle(.primaryInverse)
        }
        .buttonStyle(CircleButton(buttonColor: .primary))
        
        Button {
          XSignIn()
        } label: {
          Image(.sms)
            .resizable()
        }
        .buttonStyle(CircleButton())
        
      }
    }
    .padding(.bottom, 40)
    
  }
}

// MARK: - Previews
#Preview {
  QuikAccessView(googleSignIn: {}, appleSignIn: {}, XSignIn: {})
}
