//
//  AuthenticationScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct AuthenticationScreen: View {
  
  // MARK: - Private Properties
  @State private var authViewModel: AuthViewModel
  
  @State private var showPassword: Bool = false
  @Namespace var animation
  @Environment(\.colorScheme) var colorScheme
  
  // MARK: - Init
  init(viewModel: AuthViewModel) {
    _authViewModel = State(initialValue: viewModel)
  }
  
  // MARK: - Body
  var body: some View {
    @Bindable var authViewModel = authViewModel
    
    ZStack {
      Color.darkSlate.ignoresSafeArea()
      
      VStack(spacing: 20) {
        
        Header()
        
        //AuthenticationStateView(selectedState: $selectedState)
        
        // MARK: - Login & Register
        VStack(spacing: 0) {
          
          AuthenticationTabView(selectedTab: $authViewModel.selectedTap)
          
          Divider()
            .padding(.top, 8)
            .opacity(0.3)
          
          VStack(alignment: .leading, spacing: 20) {
            
            if authViewModel.selectedTap == .register {
              VStack(alignment: .leading, spacing: 8) {
                Text("USER NAME")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(.secondary)
                  .tracking(0.5)
                
                AppTextField(type: .name, placeholder: "Muath Omarieh", text: $authViewModel.displayName)
                
              }
            }
            
            /// Email & UserName Field
            VStack(alignment: .leading, spacing: 8) {
              Text("EMAIL OR USERNAME")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .tracking(0.5)
              
              AppTextField(type: .email, placeholder: "name@journey.com", text: $authViewModel.email)
              
            }
            
            /// Password Field
            VStack(alignment: .leading, spacing: 8) {
              HStack {
                Text("PASSWORD")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(.secondary)
                  .tracking(0.5)
                
                Spacer()
                
                Button(action: {}) {
                  Text("Forgot?")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.primaryCoral)
                }
              }
              
              AppTextField(type: .password, placeholder: "123456", text: $authViewModel.password)
              
            }
            
            Button {
              Task {
                await authViewModel.signWithEmail()
              }
            } label: {
              HStack {
                Text("Sign In")
                Image(systemName: "arrow.right")
              }
            }
            .buttonStyle(RoundedGradientButtonStyle())
            
          }
          .padding(24)
        }
        .background(
          ZStack {
            RoundedRectangle(cornerRadius: 24)
              .fill(colorScheme == .dark ? Color.white.opacity(0.05) : Color.white.opacity(0.7))
            RoundedRectangle(cornerRadius: 24)
              .stroke(style: StrokeStyle(lineWidth: 0.5))
              .fill(Color.secondary)
          }
        )
        .padding(.horizontal, 20)
        
        // MARK: - Quick Access
        QuikAccessView {
          Task {
            await authViewModel.signInWithGoogle()
          }
        } appleSignIn: {
          // Apple
        } XSignIn: {
          // X
        }
        
      }
    }
    
  }
}




// MARK: - Previews
#Preview {
  AuthenticationScreen(viewModel: PreviewContainer.make().makeAuthViewModel(selectedUserType: .Traveler))
}


