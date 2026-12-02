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
    case arView = "AR View"
    case more = "More"
  }

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: DetailsViewModel
  @State private var selectedTab: Section = .about
  @Namespace private var animation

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
            .frame(height: 300)

          BottomSheetCard(
            place: place,
            selectedTab: $selectedTab,
            animation: animation,
            narration: viewModel.narration,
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
    .task {
      await viewModel.load()
    }
    .onDisappear {
      viewModel.stopNarration()
    }
  }

  // MARK: - Actions
  private func startChallenge() {
    appViewModel.router.push(.addPost)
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
