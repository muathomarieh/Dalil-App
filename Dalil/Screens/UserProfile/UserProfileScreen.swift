//
//  UserProfileScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import SwiftUI

/// Another traveler's profile, opened by tapping their name or photo on a post, comment, or review.
struct UserProfileScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @Environment(AppContainer.self) private var container
  @State private var viewModel: UserProfileViewModel
  /// The post whose comments are open in the popup.
  @State private var commentsPost: Post?

  // MARK: - Init
  init(viewModel: UserProfileViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    ZStack {
      LinearGradient.backgroundGradient.ignoresSafeArea()
      content
    }
    .navigationTitle(viewModel.profile?.displayName ?? "")
    .navigationBarTitleDisplayMode(.inline)
    .task { await viewModel.load() }
    .refreshable { await viewModel.load() }
    .fullScreenCover(item: $commentsPost) { post in
      PostCommentsPopup(
        post: viewModel.posts.first { $0.id == post.id } ?? post,
        viewModel: makeCommentsViewModel(for: post),
        onLike: { Task { await viewModel.toggleLike(post) } },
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
    if let profile = viewModel.profile {
      ScrollView {
        VStack(spacing: 0) {
          header(profile)

          CollectedAchievementsCard(
            earned: viewModel.achievements,
            totalCount: viewModel.totalAchievements,
            isLoading: viewModel.isLoading,
            emptyMessage: "No achievements yet."
          )
          .padding(.horizontal, Spacing.md)
          .padding(.top, Spacing.xxl)

          LevelProgressCard(stats: profile.stats, requiredXP: profile.stats.nextLevelXP, progress: profile.stats.levelProgress)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)

          posts
        }
        .padding(.bottom, Spacing.xxl)
      }
      .scrollIndicators(.hidden)
    } else if let loadError = viewModel.loadError {
      ContentUnavailableView {
        Label("Couldn't Load Profile", systemImage: "person.crop.circle.badge.exclamationmark")
      } description: {
        Text(loadError)
      } actions: {
        Button("Try Again") {
          Task { await viewModel.load() }
        }
        .tint(Color.accentBrand)
      }
    } else {
      ProgressView()
    }
  }

  private func header(_ profile: PublicProfile) -> some View {
    VStack(spacing: Spacing.xs) {
      ProfileImage(imageUrl: profile.avatarURL, level: profile.stats.level, diameter: 120)
        .accessibilityLabel(profile.displayName)
        .accessibilityValue("Level \(profile.stats.level)")
        .padding(.top, Spacing.lg)

      Text(profile.displayName)
        .font(.title.weight(.semibold))
        .foregroundStyle(Color.textPrimary)
        .padding(.top, Spacing.lg)

      Text(profile.stats.currentTitle)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.accentBrand)

      if !profile.bio.isEmpty {
        Text(profile.bio)
          .font(.body)
          .italic()
          .foregroundStyle(Color.textSecondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, Spacing.xxl)
          .padding(.top, Spacing.xs)
      }

      Text("Joined \(profile.createdAt.formatted(.dateTime.month(.wide).year().locale(.app)))")
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.top, Spacing.xxs)
    }
    .frame(maxWidth: .infinity)
  }

  // MARK: - Posts
  @ViewBuilder
  private var posts: some View {
    SectionHeader(title: "Posts")
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Spacing.md)
      .padding(.top, Spacing.xxl)

    if viewModel.posts.isEmpty && !viewModel.isLoading {
      Text("No posts yet.")
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.sm)
    } else {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: Spacing.xl, alignment: .top)],
                spacing: Spacing.xxl) {
        ForEach(viewModel.posts) { post in
          FlippableCardView(decoration: post.decoration) {
            PostCardFront(post: post,
                          onLike: { Task { await viewModel.toggleLike(post) } },
                          onComments: { setCommentsPost(post) })
          } back: {
            PostCardBack(post: post, onVisit: post.placeId.map { placeId in { appViewModel.router.push(.detail(placeId: placeId)) } })
          }
          .task { await viewModel.loadMoreIfNeeded(after: post) }
        }
      }
      .padding(.horizontal, Spacing.md)
      .padding(.top, Spacing.lg)

      if viewModel.isLoadingMore {
        ProgressView().padding()
      }
    }
  }

  // MARK: - Actions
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
}

// MARK: - Previews
#Preview {
  NavigationStack {
    UserProfileScreen(viewModel: PreviewContainer.make().makeUserProfileViewModel(userId: SampleData.reviewers[0].id))
  }
  .previewEnvironment()
}
