//
//  CommunityScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

struct CommunityScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @Environment(AppContainer.self) private var container
  @State private var viewModel: CommunityViewModel
  @State private var isSearching = false
  /// The post whose comment section is open.
  @State private var commentsPost: Post?
  @Namespace private var searchAnimation

  // MARK: - Init
  init(viewModel: CommunityViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    VStack(spacing: 0) {
      TopBarView(
        userImageUrl: appViewModel.user?.avatarURL,
        isSearching: $isSearching,
        searchAnimation: searchAnimation,
        onProfileTap: { appViewModel.router.push(.profile) }
      )

      if isSearching {
        HStack(spacing: Spacing.sm) {
          SearchBar(text: $viewModel.searchText, prompt: "Search posts and #hashtags")
            .matchedGeometryEffect(id: "SearchBar", in: searchAnimation)
          Button("Cancel") {
            withAnimation(.easeInOut) {
              viewModel.searchText = ""
              isSearching = false
            }
          }
          .tint(Color.accentBrand)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.xs)
      }

      CategoriesView(selectedCategory: Binding(
        get: { viewModel.selectedCategory },
        set: { category in Task { await viewModel.selectCategory(category) } }
      ))

      content
    }
    .background(Color.appBackground.ignoresSafeArea())
    .overlay(alignment: .bottomTrailing) {
      FloatingButtonView(accessibilityLabel: "New post") {
        appViewModel.router.push(.addPost)
      }
      .padding(Spacing.xl)
    }
    .task {
      // Runs on every appearance, so a post created in AddPost shows up on return.
      await viewModel.refresh()
    }
    .background { SearchTask(viewModel: viewModel) }
    // A popup in the middle of the screen over everything (tab bar included); it animates itself,
    // so the cover's own slide is turned off when it opens and closes.
    .fullScreenCover(item: $commentsPost) { post in
      PostCommentsPopup(
        post: viewModel.posts.first { $0.id == post.id } ?? post,
        viewModel: makeCommentsViewModel(for: post),
        onLike: { like(post) },
        onClose: { setCommentsPost(nil) }
      )
      .presentationBackground(.clear)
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

  // MARK: - Content
  @ViewBuilder
  private var content: some View {
    if viewModel.isLoading && viewModel.posts.isEmpty {
      ProgressView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if let loadError = viewModel.loadError {
      ContentUnavailableView {
        Label("Couldn't Load Posts", systemImage: "wifi.exclamationmark")
      } description: {
        Text(loadError)
      } actions: {
        Button("Try Again") {
          Task { await viewModel.refresh() }
        }
        .tint(Color.accentBrand)
      }
    } else if viewModel.posts.isEmpty {
      if viewModel.activeQuery.isEmpty {
        ContentUnavailableView(
          "No Stories Yet",
          systemImage: "text.bubble",
          description: Text("Be the first to share a \(viewModel.selectedCategory.title) moment from Jordan.")
        )
      } else {
        ContentUnavailableView.search(text: viewModel.activeQuery)
      }
    } else {
      feed
    }
  }

  private var feed: some View {
    ScrollView {
      VStack(spacing: 0) {
        // One card per row on iPhone, side by side on iPad and Mac; the extra spacing leaves room for
        // each card's pin or tape.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: Spacing.xl, alignment: .top)],
                  spacing: Spacing.xxl) {
          ForEach(viewModel.posts) { post in
            card(for: post)
              .task {
                await viewModel.loadMoreIfNeeded(after: post)
              }
          }
        }

        if viewModel.isLoadingMore {
          ProgressView()
            .padding()
        }
      }
      .padding(.horizontal, Spacing.md)
      .padding(.top, Spacing.lg)
      // Room for the floating button.
      .padding(.bottom, 80)
    }
    .scrollIndicators(.hidden)
    .refreshable {
      await viewModel.refresh()
    }
  }

  // MARK: - Cards
  private func card(for post: Post) -> some View {
    FlippableCardView(decoration: post.decoration) {
      PostCardFront(post: post, onLike: { like(post) }, onComments: { setCommentsPost(post) })
    } back: {
      PostCardBack(post: post, onVisit: visitAction(for: post))
    }
  }

  // MARK: - Actions
  private func like(_ post: Post) {
    Task { await viewModel.toggleLike(post) }
  }

  private func setCommentsPost(_ post: Post?) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) { commentsPost = post }
  }

  private func makeCommentsViewModel(for post: Post) -> PostCommentsViewModel {
    let commentsViewModel = container.makePostCommentsViewModel(post: post, currentUserId: appViewModel.user?.id)
    commentsViewModel.onCountChange = { [viewModel] count in
      viewModel.setCommentsCount(count, postId: post.id)
    }
    return commentsViewModel
  }

  /// Opens the place screen when the post is tagged with one of Dalil's places.
  private func visitAction(for post: Post) -> (() -> Void)? {
    guard let placeId = post.placeId else { return nil }
    return { appViewModel.router.push(.detail(placeId: placeId)) }
  }
}

// MARK: - Search Task
/// Searches as the text changes. On its own so typing doesn't redraw the feed.
private struct SearchTask: View {
  let viewModel: CommunityViewModel

  var body: some View {
    Color.clear
      .task(id: viewModel.searchText) {
        await viewModel.searchTextChanged()
      }
  }
}

// MARK: - Previews
#Preview("CommunityScreen - Dark Mode") {
  CommunityScreen(viewModel: PreviewContainer.make().makeCommunityViewModel())
    .preferredColorScheme(.dark)
    .previewEnvironment()
}

#Preview("CommunityScreen - Light Mode") {
  CommunityScreen(viewModel: PreviewContainer.make().makeCommunityViewModel())
    .preferredColorScheme(.light)
    .previewEnvironment()
}
