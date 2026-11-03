//
//  SettingsScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct SettingsScreen: View {
  
  // MARK: - Private Properties
  @State private var isDarkMode = true
  @State private var showLogoutConfirmation = false
  @Environment(AppViewModel.self) private var appViewModel
  
  // MARK: - Body
  var body: some View {
    
    @Bindable var appViewModel = appViewModel
    ZStack {
      Color.darkSlate.ignoresSafeArea()
      
      ScrollView {
        VStack(alignment: .leading, spacing: 25) {
          
          // MARK: - APP PREFERENCES
          SectionHeader(title: "APP PREFERENCES", color: .primary)
          VStack(spacing: 0) {
            SettingRow(
                icon: "globe",
                title: "Language",
                value: appViewModel.selectedLanguage,
                showChevron: false,
                onLanguageChange: { newLang in
                    appViewModel.updateLanguage(newLang)
                },
            )
            Divider()
            ToggleRow(icon: "moon.fill", title: "Dark Mode", isOn: $appViewModel.isDarkModeEnabled)
          }
          .glassMorphism()
          
          // MARK: - SUPPORT & FEEDBACK
          SectionHeader(title: "SUPPORT & FEEDBACK", color: .primary)
          VStack(spacing: 0) {
            SettingRow(icon: "ladybug.fill", title: "Report a Bug")
            Divider()
            Button(action: { /* Call Action */ }) {
              HStack {
                Image(systemName: "headphones")
                Text("Concierge Help Call")
                  .fontWeight(.bold)
              }
            }
            .buttonStyle(RoundedGradientButtonStyle())
            .padding()
          }
          .glassMorphism()
          
          // MARK: - ACCOUNT
          SectionHeader(title: "ACCOUNT", color: .primary)
          VStack(spacing: 0) {
            SettingRow(icon: "person.fill", title: "Personal Information")
              .onTapGesture {
                
              }
            Divider()
            SettingRow(icon: "shield.lefthalf.filled", title: "Security & Privacy")
              .onTapGesture {
                
              }
            Divider()
            SettingRow(icon: "rectangle.portrait.and.arrow.right", title: "Logout", textColor: .red, showChevron: false)
                .onTapGesture {
                    showLogoutConfirmation = true
                }
                .confirmationDialog("Are you sure?", isPresented: $showLogoutConfirmation, titleVisibility: .visible) { // TODO: - Confirmation Dialog
                    Button("Logout", role: .destructive) {
                        appViewModel.signOut()
                    }
                }
          }
          .glassMorphism()
          
          // MARK: - FOOTER
          VStack(spacing: 4) {
            Text("Dalil v2.4.0 (Jordan Edition)")
            Text("Crafted for the Cultural Heritage Society")
          }
          .font(.caption)
          .foregroundColor(.secondary)
          .frame(maxWidth: .infinity)
          .padding(.top, 20)
        }
        .padding(20)
      }
    }
    
  }
}

// MARK: - Previews
#Preview("Settings Screen - Dark Mode") {
  SettingsScreen()
    .environment(DependencyContainer.shared.makeAppViewModel())
    .preferredColorScheme(.dark)
}

#Preview("Settings Screen - Light Mode") {
  SettingsScreen()
    .environment(DependencyContainer.shared.makeAppViewModel())
    .preferredColorScheme(.light)
}
