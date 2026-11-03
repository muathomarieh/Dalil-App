//
//  AIChatScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 06/02/2026.
//

import SwiftUI

/// Not linked from the app yet: it waits for an AI service (Phase 3).
struct AIChatScreen: View {

  // MARK: - Private Properties
  @State private var viewModel: AIChatViewModel
  @Environment(\.dismiss) private var dismiss

  // MARK: - Init
  init(viewModel: AIChatViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    VStack(spacing: 0) {
      AIChatScreenHeader(onBack: { dismiss() }, onNewChat: viewModel.startNewChat)

      if viewModel.messages.isEmpty {
        EmptyStateView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: Spacing.md) {
            ForEach(viewModel.messages) { message in
              ChatBubble(message: message.text, isFromCurrentUser: message.isFromCurrentUser)
            }
          }
          .padding(.vertical, Spacing.md)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
      }
    }
    .safeAreaInset(edge: .bottom) {
      AITextField(text: $viewModel.draft, isSendEnabled: viewModel.canSend, onSend: viewModel.send)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .toolbar(.hidden, for: .navigationBar)
  }
}

// MARK: - Previews
#Preview {
  AIChatScreen(viewModel: PreviewContainer.make().makeAIChatViewModel())
}
