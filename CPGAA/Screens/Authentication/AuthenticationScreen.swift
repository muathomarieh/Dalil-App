//
//  AuthenticationScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct AuthenticationScreen: View {
  
  
  enum AuthTab: String, CaseIterable, Identifiable {
    case login = "Login"
    case register = "Register"
    var id: String { rawValue }
  }
  
  // MARK: - Private Properties
  @State private var selectedState: AuthenticationState = .Traveler
  @State private var selectedTab: AuthTab = .login
  @State private var name: String = ""
  @State private var email: String = ""
  @State private var password: String = ""
  @State private var showPassword: Bool = false
  @Namespace var animation
  @Environment(\.colorScheme) var colorScheme
  
  // MARK: - Body
  
  var body: some View {
    ZStack {
      Color.darkSlate.ignoresSafeArea()
      
      VStack(spacing: 20) {
        
        Header()
        
        //AuthenticationStateView(selectedState: $selectedState)
        
        // MARK: - Login & Register
        VStack(spacing: 0) {
          HStack(spacing: 40) {
            
            ForEach(AuthTab.allCases) { tab in
              Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                  selectedTab = tab
                }
              }) {
                VStack(spacing: 8) {
                  Text(tab.rawValue)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selectedTab == tab ? Color.primary : Color.secondary)
                  
                  if selectedTab == tab {
                    Rectangle()
                      .fill(.primaryCoral)
                      .frame(height: 3)
                      .matchedGeometryEffect(id: "Tab", in: animation)
                  } else {
                    Rectangle()
                      .fill(Color.clear)
                      .frame(height: 3)
                  }
                }
              }
            }
            Spacer()
          }
          .padding(.horizontal)
          .padding(.top, 24)
          
          Divider()
            .padding(.top, 8)
            .opacity(0.3)
          
          VStack(alignment: .leading, spacing: 20) {
            
            if selectedTab == .register {
              VStack(alignment: .leading, spacing: 8) {
                Text("USER NAME")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(.secondary)
                  .tracking(0.5)
                
                AppTextField(type: .name, placeholder: "Muath Omarieh", text: $email)
                
              }
            }
            
            /// Email & UserName Field
            VStack(alignment: .leading, spacing: 8) {
              Text("EMAIL OR USERNAME")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .tracking(0.5)
  
              AppTextField(type: .email, placeholder: "name@journey.com", text: $email)
              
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
              
              AppTextField(type: .password, placeholder: "123456", text: $password)
              
            }
            
            Button {
              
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
        VStack(spacing: 16) {
          SidedDividedText()
            .textContentType(.oneTimeCode)
          HStack(spacing: 20) {
            
            Button {
              
            } label: {
              Image(.google)
                .resizable()
            }
            .buttonStyle(CircleButton())
            
            Button {
              
            } label: {
              Image(.apple1)
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(.primaryInverse)
            }
            .buttonStyle(CircleButton(buttonColor: .primary))
            
            Button {
              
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
  }
}

// MARK: - Previews

#Preview {
  AuthenticationScreen()
}


