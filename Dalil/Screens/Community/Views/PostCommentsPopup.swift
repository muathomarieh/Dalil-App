//
//  PostCommentsPopup.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import SwiftUI

/// A post's comment section as a popup in the middle of the screen: the post at the top, its
/// comments under it (oldest first), and a composer pinned to the bottom of the card.
struct PostCommentsPopup: View {

  // MARK: - Properties
  /// The post as the feed shows it now, so its like count follows the heart in the popup.
  let post: Post
  let onLike: () -> Void
  let onClose: () -> Void

  // MARK: - Private Properties
  @State private var viewModel: PostCommentsViewModel
  @FocusState private var isComposerFocused: Bool
  @Environment(\.reducesMotion) private var reducesMotion
  @Environment(\.openUserProfile) private var openUserProfile
  @State private var isShown = false

  // MARK: - Init
  init(post: Post, viewModel: PostCommentsViewModel, onLike: @escaping () -> Void, onClose: @escaping () -> Void) {
    self.post = post
    self.onLike = onLike
    self.onClose = onClose
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    GeometryReader { proxy in
      ZStack {
        Color.black.opacity(isShown ? 0.55 : 0)
          .ignoresSafeArea()
          .onTapGesture { close() }
          .accessibilityHidden(true)

        card
          // A profile opens in the navigation stack behind this popup, so the popup closes first.
          .environment(\.openUserProfile) { userId in close { openUserProfile(userId) } }
          .frame(maxWidth: 560, maxHeight: proxy.size.height * 0.86)
          .padding(.horizontal, Spacing.md)
          .scaleEffect(isShown || reducesMotion ? 1 : 0.94)
          .opacity(isShown ? 1 : 0)
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .task {
      withAnimation(reducesMotion ? .none : .spring(response: 0.32, dampingFraction: 0.86)) { isShown = true }
      await viewModel.load()
    }
    .alert("Something Went Wrong", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }

  // MARK: - Card
  private var card: some View {
    VStack(spacing: 0) {
      header
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            postSection
            Divider().padding(.vertical, Spacing.sm)
            comments
          }
          .padding(.horizontal, Spacing.md)
          .padding(.bottom, Spacing.md)
        }
        .scrollDismissesKeyboard(.interactively)
        // Show the comment the user just sent.
        .onChange(of: viewModel.comments.last?.id) { _, id in
          guard let id, !viewModel.isLoadingMore else { return }
          withAnimation { proxy.scrollTo(id, anchor: .bottom) }
        }
      }
      Divider()
      CommentComposer(viewModel: viewModel, isFocused: $isComposerFocused)
    }
    // `surface` is translucent in Dark Mode; the app background under it keeps the card opaque.
    .background {
      RoundedRectangle(cornerRadius: Radius.xl).fill(Color.appBackground)
        .overlay(RoundedRectangle(cornerRadius: Radius.xl).fill(Color.surface))
    }
    .clipShape(RoundedRectangle(cornerRadius: Radius.xl))
    .overlay(RoundedRectangle(cornerRadius: Radius.xl).stroke(Color.hairline, lineWidth: 0.5))
    .shadow(color: .black.opacity(0.35), radius: 30, y: 12)
    .accessibilityAddTraits(.isModal)
  }

  private var header: some View {
    HStack {
      Button { close() } label: {
        Image(systemName: "xmark")
          .font(.headline)
          .foregroundStyle(Color.textPrimary)
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Close")
      Spacer()
      Text("Post")
        .font(.headline)
      Spacer()
      // Balances the close button so the title stays centred.
      Color.clear.frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
    }
    .padding(.horizontal, Spacing.xs)
  }

  // MARK: - Post
  private var postSection: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      Button {
        close { openUserProfile(post.author.id) }
      } label: {
        HStack(spacing: Spacing.sm) {
          ProfileImage(imageUrl: post.author.avatarURL, diameter: 44)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(post.author.displayName)
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Color.textPrimary)
            Text(subtitle)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityHint("Opens the profile")

      if let title = post.title {
        Text(title)
          .font(.title3.bold())
          .foregroundStyle(Color.textPrimary)
      }
      if !post.text.isEmpty {
        Text(post.text)
          .font(.body)
          .foregroundStyle(Color.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
      if let image = post.imageURLs.first {
        PlaceImage(source: image)
          .frame(maxWidth: .infinity)
          .frame(height: 220)
          .clipShape(RoundedRectangle(cornerRadius: Radius.md))
          .accessibilityHidden(true)
      }
      if !post.hashtags.isEmpty {
        HashtagsRow(hashtags: post.hashtags)
      }
      HStack(spacing: Spacing.md) {
        Label("\(viewModel.commentsCount.compactFormatted)", systemImage: "bubble.right")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .accessibilityLabel("\(viewModel.commentsCount) comments")
        LikeButton(isLiked: post.likedByMe, count: post.likesCount, action: onLike)
        Spacer()
      }
    }
    .padding(.top, Spacing.md)
  }

  /// Date and place of the post, in the app's language.
  private var subtitle: String {
    let date = post.createdAt.formatted(.dateTime.month(.abbreviated).day().locale(.app))
    let place = post.placeName ?? post.location
    return [date, place].compactMap { $0 }.joined(separator: " · ")
  }

  // MARK: - Comments
  @ViewBuilder
  private var comments: some View {
    if !viewModel.hasLoaded && viewModel.isLoading {
      ProgressView()
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xl)
    } else if let loadError = viewModel.loadError {
      ContentUnavailableView {
        Label("Couldn't Load Comments", systemImage: "wifi.exclamationmark")
      } description: {
        Text(loadError)
      } actions: {
        Button("Try Again") {
          Task { await viewModel.refresh() }
        }
        .tint(Color.accentBrand)
      }
    } else if viewModel.isEmpty {
      ContentUnavailableView(
        "No Comments Yet",
        systemImage: "bubble.left.and.bubble.right",
        description: Text("Be the first to say something about this story.")
      )
    } else {
      ForEach(viewModel.comments) { comment in
        PostCommentRow(
          comment: comment,
          isMine: viewModel.isMine(comment),
          isPostAuthor: comment.author.id == viewModel.post.author.id,
          canDelete: viewModel.canDelete(comment),
          isDeleting: viewModel.deletingIds.contains(comment.id),
          onDelete: { Task { await viewModel.delete(comment) } }
        )
        .id(comment.id)
        .task { await viewModel.loadMoreIfNeeded(after: comment) }
        Divider()
      }
      if viewModel.isLoadingMore {
        ProgressView()
          .frame(maxWidth: .infinity)
          .padding(.vertical, Spacing.sm)
      }
    }
  }

  // MARK: - Actions
  /// Fades out, dismisses, then runs `then` (for example opening a profile behind the popup).
  private func close(then: @escaping @MainActor () -> Void = {}) {
    isComposerFocused = false
    withAnimation(reducesMotion ? .none : .easeOut(duration: 0.18)) { isShown = false }
    Task {
      try? await Task.sleep(for: .milliseconds(reducesMotion ? 0 : 180))
      onClose()
      then()
    }
  }
}

// MARK: - Composer
/// On its own so typing doesn't redraw the post and its comments.
private struct CommentComposer: View {

  // MARK: - Properties
  @Bindable var viewModel: PostCommentsViewModel
  @FocusState.Binding var isFocused: Bool

  // MARK: - Body
  var body: some View {
    VStack(alignment: .trailing, spacing: Spacing.xxs) {
      HStack(alignment: .bottom, spacing: Spacing.sm) {
        TextField("Add a comment…", text: $viewModel.draft, axis: .vertical)
          .lineLimit(1...4)
          .focused($isFocused)
          .padding(.horizontal, Spacing.md)
          .padding(.vertical, Spacing.sm)
          .background(Color.appBackground, in: RoundedRectangle(cornerRadius: Radius.lg))
          .submitLabel(.send)

        Button {
          Task {
            if await viewModel.send() { isFocused = false }
          }
        } label: {
          Group {
            if viewModel.isSending {
              ProgressView()
            } else {
              Image(systemName: "arrow.up")
                .font(.headline.weight(.bold))
            }
          }
          .foregroundStyle(.white)
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
          .background(viewModel.canSend ? Color.accentBrand : Color.secondary.opacity(0.4), in: Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!viewModel.canSend)
        .accessibilityLabel("Send comment")
      }

      if viewModel.remainingCharacters < 50 {
        Text("\(viewModel.remainingCharacters) characters left")
          .font(.caption)
          .foregroundStyle(viewModel.remainingCharacters < 0 ? Color.red : Color.secondary)
          .monospacedDigit()
      }
    }
    .padding(Spacing.sm)
  }
}

// MARK: - Previews
#Preview {
  let container = PreviewContainer.make()
  Color.gray
    .overlay {
      PostCommentsPopup(
        post: SampleData.posts[0],
        viewModel: container.makePostCommentsViewModel(post: SampleData.posts[0], currentUserId: SampleData.traveler.id),
        onLike: {}, onClose: {}
      )
    }
}
