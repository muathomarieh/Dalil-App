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
  @State private var messages: [ChatMassege] = [
    ChatMassege(text: "Hey! How can I help you today?", isFromCurrentUser: false),
    ChatMassege(text: "Give me a quick summary of yesterday's sales.", isFromCurrentUser: true),
    ChatMassege(text: "Sure — yesterday you had 124 orders totaling $3,482. Top product was the Eco Bottle.", isFromCurrentUser: false),
    ChatMassege(text: "Nice. Can you draft a short update for the team?", isFromCurrentUser: true),
    ChatMassege(text: "Draft: Yesterday we processed 124 orders for $3,482 in revenue. The Eco Bottle led sales. 📈", isFromCurrentUser: false)
  ]
  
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
