//
//  AIChatScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 06/02/2026.
//

import SwiftUI

struct ChatMassege: Identifiable {
  var id: UUID = UUID()
  var text: String
  var isFromCurrentUser: Bool
}

struct AIChatScreen: View {
  
  // MARK: - Private Properties
  @State private var messages: [ChatMassege] = []
  
  @State private var message: String = ""
  
  // MARK: - Body
  var body: some View {
    ZStack {
      Color.darkSlate.ignoresSafeArea()
      
      if messages.isEmpty {
        EmptyStateView()
      } else {
        ScrollView {
          LazyVStack(spacing: 16) {
            ForEach(messages) { message in
              ChatBubble(message: message.text, isFromCurrentUser: message.isFromCurrentUser)
            }
          }
          .padding(.top, 120)
          .padding(.bottom, 100)
        }
      }
      
      VStack {
        Spacer()
        AITextField(text: $message)
      }
      
      AIChatScreenHeader()
    }
  }

}

#Preview {
  AIChatScreen()
}
