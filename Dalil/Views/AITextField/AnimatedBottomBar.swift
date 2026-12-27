//
//  AnimatedBottomBar.swift
//  Dalil
//
//  Created by Muath Omarieh on 11/01/2026.
//

import SwiftUI

struct AnimatedBottomBarAdvanced<LeadingAction: View, TrailingAction: View, MainAction: View>: View {
  
  // MARK: - Properties
  var hint: LocalizedStringKey
  @Binding var text: String
  @FocusState.Binding var isFocused: Bool
  @ViewBuilder var leadingAction: () -> LeadingAction
  @ViewBuilder var trailingAction: () -> TrailingAction
  @ViewBuilder var mainAction: () -> MainAction
  
  // MARK: - Body
  var body: some View {
    let mainLayout = isFocused ? AnyLayout(ZStackLayout(alignment: .bottomTrailing)): AnyLayout(HStackLayout(alignment: .bottom, spacing: 10))
    let shape = RoundedRectangle(cornerRadius: isFocused ? 25 : 30)
    
    ZStack {
      mainLayout {
        let subLayout = isFocused ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 20)): AnyLayout(ZStackLayout(alignment: .trailing))
        
        subLayout {
          TextField(hint, text: $text, axis: .vertical)
            .lineLimit(5)
            .focused(_isFocused)
          
          /// Trailing & leading Action View
          HStack(spacing: 10) {
            /// Leading Actions with staggered animation
            HStack(spacing: 10) {
              ForEach(subviews: leadingAction()) { subview in
                subview
                  .frame(width: 35, height: 35)
                  .contentShape(.rect)
              }
            }
            .allowsHitTesting(isFocused)
            .opacity(isFocused ? 1 : 0)
            .scaleEffect(isFocused ? 1 : 0.5)
            
            Spacer(minLength: 0)
            
            trailingAction()
              .frame(width: 35, height: 35)
              .contentShape(.rect)
              .rotation3DEffect(
                .degrees(isFocused ? 0 : 180),
                axis: (x: 0, y: 1, z: 0)
              )
              .scaleEffect(isFocused ? 1 : 0.8)

          }
        }
        .frame(height: isFocused ? nil : 50)
        .padding(.leading, 15)
        .padding(.trailing, isFocused ? 15 : 10)
        .padding(.bottom, isFocused ? 10 : 0)
        .padding(.top, isFocused ? 20 : 0)
        .background {
          // A plain fill and one shadow: a material blurs what is behind it again on every frame.
          shape
            .fill(Color.appBackground)
            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
            .overlay { shape.fill(Color.surface) }
        }
        
        if !isFocused {
          mainAction()
            .frame(width: 50, height: 50)
            .clipShape(.circle)
            .scaleEffect(isFocused ? 0.8 : 1)
            .background {
              Circle()
                .fill(Color.appBackground)
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                .overlay { Circle().fill(Color.surface) }
                .scaleEffect(isFocused ? 1.2 : 1)
                .opacity(isFocused ? 0 : 1)
            }
        }
      }
    }
    .geometryGroup()
    .animation(.spring(response: 0.35, dampingFraction: 1), value: isFocused)
    
  }
}

// MARK: - Previews
#Preview {
  @Previewable @FocusState var isFocused: Bool
  AITextField(text: .constant(""), isFocused: $isFocused)
}
