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
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Init
  init(viewModel: DetailsViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if let place = viewModel.place {
        VStack(spacing: 0) {
          PagingImageView(images: place.images)
            // Large accessibility text needs the room more than the photo does.
            .frame(height: dynamicTypeSize.isAccessibilitySize ? 200 : 300)

          BottomSheetCard(
            place: place,
            selectedTab: $selectedTab,
            animation: animation,
            narration: viewModel.narration,
            reviews: viewModel.reviews,
            onStartAR: { appViewModel.router.push(.arExperience(placeId: place.id)) },
            onStartChallenge: startChallenge
          )
        }
        .ignoresSafeArea(edges: .top)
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

  // MARK: - Actions
  private func startChallenge() {
    isPhotoChallengePresented = true
  }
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
