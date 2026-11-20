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

      OryxMascotView(
        emotion: viewModel.mascotEmotion,
        isTalking: viewModel.isMascotTalking,
        waveCount: viewModel.mascotWaveCount
      )
      .frame(height: viewModel.messages.isEmpty ? 300 : 170)
      .frame(maxWidth: .infinity)
      .padding(.top, Spacing.xs)
      .animation(.smooth, value: viewModel.messages.isEmpty)

      if viewModel.messages.isEmpty {
        EmptyStateView()
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .padding(.top, Spacing.md)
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
    .task { viewModel.greet() }
  }
}

// MARK: - Previews
#Preview {
  AIChatScreen(viewModel: PreviewContainer.make().makeAIChatViewModel())
}
