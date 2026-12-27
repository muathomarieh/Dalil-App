//
//  AIChatScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 06/02/2026.
//

import SwiftUI

/// The AI guide: answers about Dalil's places (RAG over the place guides, `ai-chat` Edge Function)
/// while the oryx reacts. A tab for questions about any place; also opened from a place's details, focused
/// on that place.
struct AIChatScreen: View {

  // MARK: - Properties
  /// The root of its tab: there is nothing to go back to.
  private let isTab: Bool

  // MARK: - Private Properties
  @State private var viewModel: AIChatViewModel
  @FocusState private var isWriting: Bool
  @Environment(\.dismiss) private var dismiss
  @Environment(AppViewModel.self) private var appViewModel

  // MARK: - Init
  init(viewModel: AIChatViewModel, isTab: Bool = false) {
    _viewModel = State(initialValue: viewModel)
    self.isTab = isTab
  }

  // MARK: - Body
  var body: some View {
    VStack(spacing: 0) {
      AIChatScreenHeader(placeName: viewModel.placeName, onBack: isTab ? nil : { dismiss() },
                         onNewChat: viewModel.startNewChat)

      OryxMascotView(
        emotion: viewModel.mascotEmotion,
        isTalking: viewModel.isMascotTalking,
        waveCount: viewModel.mascotWaveCount
      )
      // Shrinks when the keyboard leaves less room: content taller than the screen would push the
      // text field behind the keyboard.
      .frame(minHeight: 80, maxHeight: mascotHeight)
      .frame(maxWidth: .infinity)
      .padding(.top, Spacing.xs)
      .contentShape(.rect)
      .simultaneousGesture(swipeDown)
      .animation(.smooth, value: mascotHeight)

      if viewModel.messages.isEmpty {
        // The greeting takes the height it needs, the oryx gets the rest; scrolls with very large text.
        ViewThatFits(in: .vertical) {
          EmptyStateView(placeName: viewModel.placeName)
          ScrollView { EmptyStateView(placeName: viewModel.placeName) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.md)
        .contentShape(.rect)
        .simultaneousGesture(swipeDown)
        .layoutPriority(1)

        Spacer(minLength: 0)
          .layoutPriority(-1)
      } else {
        ScrollView {
          LazyVStack(spacing: Spacing.md) {
            ForEach(viewModel.messages) { message in
              ChatBubble(
                message: message.text,
                isFromCurrentUser: message.isFromCurrentUser,
                isTyping: message.isStreaming && message.text.isEmpty,
                isError: message.isError
              )
            }
          }
          .padding(.vertical, Spacing.md)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
      }
    }
    // A tap above the text field closes the keyboard.
    .contentShape(.rect)
    .onTapGesture { isWriting = false }
    .safeAreaInset(edge: .bottom) {
      Composer(viewModel: viewModel, isFocused: $isWriting)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .toolbar(.hidden, for: .navigationBar)
    .task {
      viewModel.greet()
      #if DEBUG
      if let question = StoreDemoLaunch.chatQuestion, viewModel.messages.isEmpty {
        viewModel.draft = question
        viewModel.send()
      }
      #endif
    }
    .onChange(of: viewModel.requestedAction) { performRequestedAction() }
    // This screen has its own oryx.
    .hidesVoiceAgent()
    // Leaving the chat cancels a reply in progress.
    .onDisappear { viewModel.stop() }
  }

  /// Closes the keyboard from the oryx and the greeting; the messages do it by scrolling.
  private var swipeDown: some Gesture {
    DragGesture(minimumDistance: 20).onEnded { drag in
      if drag.translation.height > 40 { isWriting = false }
    }
  }

  private var mascotHeight: CGFloat {
    if viewModel.messages.isEmpty { return 300 }
    return isWriting ? 96 : 170
  }

  /// "Open Petra", "write a post about…": the guide has answered, now do it.
  private func performRequestedAction() {
    guard let action = viewModel.takeAction() else { return }
    appViewModel.perform(action, visiblePlaceId: viewModel.placeId)
    if let placeId = action.placePageId, placeId == viewModel.placeId {
      dismiss() // the place's page is right under this chat
    }
  }
}

// MARK: - Composer
/// On its own so typing redraws the text field, not the oryx and every message.
private struct Composer: View {

  // MARK: - Properties
  @Bindable var viewModel: AIChatViewModel
  @FocusState.Binding var isFocused: Bool

  // MARK: - Body
  var body: some View {
    AITextField(text: $viewModel.draft, isSendEnabled: viewModel.canSend, onSend: viewModel.send,
                isFocused: $isFocused)
  }
}

// MARK: - Previews
#Preview {
  AIChatScreen(viewModel: PreviewContainer.make().makeAIChatViewModel())
    .previewEnvironment()
}

#Preview("Tab") {
  AIChatScreen(viewModel: PreviewContainer.make().makeAIChatViewModel(), isTab: true)
    .previewEnvironment()
}
