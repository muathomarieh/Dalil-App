//
//  RoleSelectionScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

struct ProfileScreen: View {
  
  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  
  // MARK: - Body
  var body: some View {
    @Bindable var appViewModel = appViewModel
    
    ZStack {
      
      LinearGradient.backgroundGradient.ignoresSafeArea()
      
      ScrollView {
        VStack(spacing: 0) {
          
          ProfileImage(
            imageUrl: appViewModel.user?.avatarURL,
            level: appViewModel.user?.stats.level,
            diameter: 130
          )
          
          /// Name
          if appViewModel.isEditingProfile {
            AppTextField(type: .name, placeholder: "Display Name", text: $appViewModel.editDisplayName)
              .padding(.horizontal, 16)
              .padding(.top, 25)
          } else {
            Text(appViewModel.user?.displayName ?? "Anonymous")
              .font(.system(size: 28, weight: .semibold))
              .foregroundColor(Color.font)
              .padding(.top, 25)
          }
          
          /// Bio Quote
          if appViewModel.isEditingProfile {
            AppTextField(type: .name, placeholder: "Bio Quote", text: $appViewModel.editBio)
              .padding(.horizontal, 16)
              .padding(.top, 16)
          } else {
            Text(appViewModel.user?.bio ?? "")
              .font(.system(size: 16, weight: .regular))
              .italic()
              .foregroundColor(.secondaryText)
              .multilineTextAlignment(.center)
              .padding(.horizontal, 32)
              .padding(.top, 16)
          }
          
          /// Collected Stamps Card
          CollectedAchievementsCard()
            .padding(.horizontal, 16)
            .padding(.top, 32)
          
          /// Level Progress Card
          if let stats = appViewModel.user?.stats {
            LevelProgressCard(stats: stats)
              .padding(.horizontal, 16)
              .padding(.top, 16)
          }
          
          Spacer()
          
        }
        
        .padding(.bottom, 20)
      }
      .scrollIndicators(.hidden)
    }
    .safeAreaInset(edge: .top) {
      HStack {
        if appViewModel.isEditingProfile {
          Button(action: {
            Task {
              await appViewModel.updateProfile()
            }
          } ) {
            Image(.check)
              .resizable()
              .renderingMode(.template)
              .frame(width: 24, height: 24)
              .foregroundStyle(.font)
          }
          Button(action: appViewModel.cancelEditing ) {
            Image(.close)
              .resizable()
              .renderingMode(.template)
              .frame(width: 24, height: 24)
              .foregroundStyle(.font)
          }
        } else {
          Button(action: appViewModel.startEditing ) {
            Image(systemName: "pencil")
              .font(.system(size: 24))
              .foregroundStyle(.font)
          }
        }
        Spacer()
        Button(action: { appViewModel.router.push(.settings) }) {
          Image(systemName: "gearshape.fill")
            .font(.system(size: 24))
            .foregroundStyle(.font)
        }
        
      }
      .padding(.horizontal, 24)
      .padding(.top, 16)
    }
    
  }
}

// MARK: - Preview
#Preview("Dark Mode") {
  ProfileScreen()
    .preferredColorScheme(.dark)
    .environment(DependencyContainer.shared.makeAppViewModel())
}

#Preview("Light Mode") {
  ProfileScreen()
    .preferredColorScheme(.light)
    .environment(DependencyContainer.shared.makeAppViewModel())
}

