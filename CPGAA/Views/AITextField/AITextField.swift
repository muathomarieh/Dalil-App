//
//  ButtonView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 11/01/2026.
//

import SwiftUI

struct AITextField: View {
  @State private var text: String = ""
  @FocusState private var isFocused: Bool
  var body: some View {
    VStack {
      Spacer(minLength: 0)
      
      let fillColor = Color.gray.opacity(0.15)
      AnimatedBottomBarAdvanced(hint: "Type something here", text: $text, isFocused: $isFocused) {
        Button {
          
        } label: {
          Image(systemName: "plus")
            .fontWeight(.medium)
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(fillColor, in: .circle)
        }
        Button {
          
        } label: {
          Image(systemName: "magnifyingglass")
            .fontWeight(.medium)
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(fillColor, in: .circle)
        }
        Button {
          
        } label: {
          Image(systemName: "mic.fill")
            .fontWeight(.medium)
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(fillColor, in: .circle)
        }

      } trailingAction: {
        Button {
          if isFocused {
            /// Keyboard opened
            isFocused = false
          } else {
            /// Mic
          }
        } label: {
          ZStack {
            Image(systemName: "checkmark")
              .fontWeight(.medium)
              .foregroundStyle(Color.white)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .background(.green.gradient, in: .circle)
              .blur(radius: isFocused ? 0 : 5)
              .opacity(isFocused ? 1 : 0)
            
            Image(systemName: "mic.fill")
              .foregroundStyle(Color.primary)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .background(fillColor, in: .circle)
              .blur(radius: !isFocused ? 0 : 5)
              .opacity(!isFocused ? 1 : 0)
          }
        }
      } mainAction: {
        Image(systemName: "paperplane.fill")
          .font(.body)
          .foregroundStyle(Color.primary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }

    }
    .padding(.horizontal, 15)
    .padding(.bottom, 10)
  }
}

#Preview {
  AITextField()
}
