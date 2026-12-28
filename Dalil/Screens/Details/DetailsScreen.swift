//
//  DetailsScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

struct DetailsScreen: View {

  enum Section: String, Hashable, CaseIterable {
    case about = "About"
    case reviews = "Reviews"
    case arView = "AR View"
    case more = "More"

    var title: LocalizedStringKey {
      switch self {
      case .about: "About"
      case .reviews: "Reviews"
      case .arView: "AR View"
      case .more: "More"
      }
    }
  }

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @Environment(AppContainer.self) private var container
  @State private var viewModel: DetailsViewModel
  @State private var selectedTab: Section = .about
  @State private var isPhotoChallengePresented = false
  @Namespace private var animation
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  // Scrolling
  @State private var scrollPosition = ScrollPosition()
  /// How far the page is pulled down past its top; the photo grows to fill it.
  @State private var pull: CGFloat = 0
  /// Height of everything above the tabs.
  @State private var headerHeight: CGFloat = 0
  @State private var tabsHeight: CGFloat = 0
  /// The photo has scrolled away: the navigation bar needs its own background.
  @State private var isBarSolid = false
  /// The title has scrolled away too: the navigation bar shows it.
  @State private var isTitleInBar = false
  /// The tabs are stuck under the navigation bar.
  @State private var areTabsPinned = false

  private var photoHeight: CGFloat { horizontalSizeClass == .regular ? 440 : 320 }

  // MARK: - Init
  init(viewModel: DetailsViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if let place = viewModel.place {
        GeometryReader { proxy in
          page(place, size: proxy.size, topInset: proxy.safeAreaInsets.top)
        }
      } else if let errorMessage = viewModel.errorMessage {
        ContentUnavailableView {
          Label("Couldn't Load Place", systemImage: "mappin.slash")
        } description: {
          Text(errorMessage)
        } actions: {
          Button("Try Again") {
            Task { await viewModel.reload() }
          }
          .tint(Color.accentBrand)
        }
      } else {
        ProgressView()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(.hidden, for: .navigationBar)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Text(viewModel.place?.name ?? "")
          .font(.headline)
          .foregroundStyle(.primary)
          .opacity(isTitleInBar ? 1 : 0)
          .accessibilityHidden(!isTitleInBar)
      }
    }
    .askGuideToolbar(place: viewModel.place)
    .voiceAgentPlace(viewModel.place)
    .voiceAgentNarration(viewModel.narration)
    .task {
      await viewModel.load()
      #if DEBUG
      if let section = StoreDemoLaunch.detailSection { selectedTab = section }
      if StoreDemoLaunch.photoChallengeAsset != nil { isPhotoChallengePresented = true }
      #endif
    }
    // "Review Petra…" said to the guide.
    .task(id: appViewModel.reviewDraft) {
      guard let draft = appViewModel.takeReviewDraft(placeId: viewModel.placeId) else { return }
      selectedTab = .reviews
      // On its own: taking the draft changes this task's id, which would cancel the loading.
      Task { await viewModel.reviews.startWriting(from: draft) }
    }
    .onDisappear {
      viewModel.stopNarration()
    }
    .sheet(isPresented: $isPhotoChallengePresented) {
      if let place = viewModel.place {
        PhotoChallengeScreen(viewModel: container.makePhotoChallengeViewModel(place: place))
      }
    }
  }

  // MARK: - Page
  /// The photo, title and info cards scroll away; the tabs stay under the navigation bar.
  private func page(_ place: Place, size: CGSize, topInset: CGFloat) -> some View {
    // Where the card's top edge meets the navigation bar.
    let barOffset = photoHeight - Spacing.lg - topInset

    return ScrollView {
      LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
        VStack(spacing: 0) {
          PagingImageView(images: place.images)
            .frame(height: photoHeight)
            .overlay(alignment: .top) {
              // Keeps the clock and battery readable on a bright photo.
              LinearGradient(colors: [Color.appBackground.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: topInset)
                .allowsHitTesting(false)
            }
            .scaleEffect((photoHeight + pull) / photoHeight, anchor: .bottom)
            // Up behind the navigation bar.
            .padding(.top, -topInset)
          BottomSheetCard(place: place)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }

        SwiftUI.Section {
          sectionContent(place)
            .padding(.horizontal, Spacing.screen)
            // Even a short section fills the screen, so changing tabs never makes the page jump.
            .frame(maxWidth: .infinity, minHeight: max(0, size.height - tabsHeight), alignment: .top)
        } header: {
          VStack(spacing: 0) {
            SectionsBar(selectedTab: $selectedTab, animation: animation)
            Divider()
          }
          .padding(.horizontal, Spacing.screen)
          .padding(.top, Spacing.xs)
          .background(Color.appBackground)
          .onGeometryChange(for: CGFloat.self, of: \.size.height) { tabsHeight = $0 }
        }
      }
    }
    .scrollIndicators(.hidden)
    .scrollEdgeEffectHidden(true, for: .top)
    .scrollPosition($scrollPosition)
    .onScrollGeometryChange(for: CGFloat.self) { max(0, -$0.scrolled) } action: { pull = $1 }
    .onScrollGeometryChange(for: Bool.self) { $0.scrolled >= barOffset } action: { isBarSolid = $1 }
    .onScrollGeometryChange(for: Bool.self) { $0.scrolled >= barOffset + 56 } action: { _, isPast in
      withAnimation(.easeInOut(duration: 0.2)) { isTitleInBar = isPast }
    }
    .onScrollGeometryChange(for: Bool.self) { $0.scrolled >= headerHeight } action: { areTabsPinned = $1 }
    .overlay(alignment: .top) {
      Color.appBackground
        .frame(height: topInset)
        .offset(y: -topInset)
        .opacity(isBarSolid ? 1 : 0)
        .allowsHitTesting(false)
    }
    .refreshable {
      if selectedTab == .reviews {
        await viewModel.reviews.refresh()
      } else {
        await viewModel.reload()
      }
    }
    .onChange(of: selectedTab) {
      // A new section starts at its top, with the tabs where they were.
      if areTabsPinned { scrollPosition.scrollTo(y: headerHeight) }
    }
  }

  @ViewBuilder
  private func sectionContent(_ place: Place) -> some View {
    switch selectedTab {
    case .about:
      AboutSectionView(place: place, narration: viewModel.narration,
                       onStartChallenge: hasPhotoChallenge(place) ? { isPhotoChallengePresented = true } : nil)
    case .reviews:
      ReviewsSectionView(place: place, viewModel: viewModel.reviews)
    case .arView:
      ARSectionView { appViewModel.router.push(.arExperience(placeId: place.id)) }
    case .more:
      MoreSectionView(place: place)
    }
  }

  /// Only the places the recognition model knows have a Photo Challenge.
  private func hasPhotoChallenge(_ place: Place) -> Bool {
    container.landmarkRecognition.supportedPlaceSlugs.contains(place.slug ?? place.id)
  }
}

private extension ScrollGeometry {
  /// Distance from the top of the page, whatever the bars above it take.
  var scrolled: CGFloat { contentOffset.y + contentInsets.top }
}

// MARK: - Preview
#Preview("Details Screen - Dark Mode") {
  NavigationStack {
    DetailsScreen(viewModel: PreviewContainer.make().makeDetailsViewModel(placeId: "petra"))
  }
  .previewEnvironment()
  .preferredColorScheme(.dark)
}

#Preview("Details Screen - Light Mode") {
  NavigationStack {
    DetailsScreen(viewModel: PreviewContainer.make().makeDetailsViewModel(placeId: "petra"))
  }
  .previewEnvironment()
  .preferredColorScheme(.light)
}
