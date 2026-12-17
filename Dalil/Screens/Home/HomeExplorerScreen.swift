//
//  HomeExplorerScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct HomeExplorerScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var homeViewModel: HomeViewModel

  // MARK: - Init
  init(viewModel: HomeViewModel) {
    _homeViewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var homeViewModel = homeViewModel

    VStack(spacing: 0) {
      CitiesExplorerHeader()
        .overlay(alignment: .topTrailing) { emergencyButton }

      SearchBar(text: $homeViewModel.searchQuery)
        .padding(.horizontal, Spacing.screen)
        .padding(.top, -28)
        .padding(.bottom, Spacing.sm)

      CategoryChips(
        items: PlaceCategory.allCases,
        selection: $homeViewModel.selectedCategory,
        title: \.title,
        icon: \.icon
      )

      content
    }
    .background(Color.appBackground.ignoresSafeArea())
    .task {
      if homeViewModel.places.isEmpty {
        await homeViewModel.loadData()
      }
    }
  }

  // MARK: - Emergency
  /// Always one tap from the first screen.
  private var emergencyButton: some View {
    Button {
      appViewModel.router.push(.emergency)
    } label: {
      Label("SOS", systemImage: "phone.fill")
        .font(.subheadline.weight(.heavy))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .foregroundStyle(.white)
        .padding(.horizontal, Spacing.sm)
        .frame(minHeight: Layout.minTapTarget - 8)
        .background(Color.red, in: Capsule())
        .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        .frame(minHeight: Layout.minTapTarget)
        .contentShape(.rect)
    }
    .buttonStyle(PressableButtonStyle())
    .padding(.trailing, Spacing.screen)
    .padding(.top, Spacing.xs)
    .accessibilityLabel("Emergency")
    .accessibilityHint("Call 911 and find the nearest hospitals")
  }

  // MARK: - Content
  @ViewBuilder
  private var content: some View {
    if homeViewModel.isLoading && homeViewModel.places.isEmpty {
      ProgressView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if let errorMessage = homeViewModel.errorMessage, homeViewModel.places.isEmpty {
      ContentUnavailableView {
        Label("Couldn't Load Places", systemImage: "wifi.exclamationmark")
      } description: {
        Text(errorMessage)
      } actions: {
        Button("Try Again") {
          Task { await homeViewModel.loadData() }
        }
        .tint(Color.accentBrand)
      }
    } else if homeViewModel.filteredPlaces.isEmpty {
      ContentUnavailableView(
        homeViewModel.searchQuery.isEmpty ? "No \(homeViewModel.selectedCategory.title) Places Yet" : "No Results",
        systemImage: homeViewModel.searchQuery.isEmpty ? homeViewModel.selectedCategory.icon : "magnifyingglass",
        description: Text(homeViewModel.searchQuery.isEmpty ? "Try another category." : "Try a different place or city name.")
      )
    } else {
      placesList
    }
  }

  private var placesList: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.md) {
        Text("\(homeViewModel.selectedCategory.title) Places")
          .font(.sectionTitle)
          .foregroundStyle(.primary)
          .accessibilityAddTraits(.isHeader)

        // One card per row on iPhone; side by side on iPad and Mac.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: Spacing.md)], spacing: Spacing.md) {
          ForEach(homeViewModel.filteredPlaces) { place in
            Button {
              appViewModel.router.push(.detail(placeId: place.id))
            } label: {
              CityCard(place: place)
            }
            .buttonStyle(PressableButtonStyle())
          }
        }
      }
      .padding(.horizontal, Spacing.screen)
      .padding(.vertical, Spacing.md)
    }
    .scrollIndicators(.hidden)
    .refreshable {
      await homeViewModel.loadData()
    }
  }
}

// MARK: - Preview
#Preview("Home - Dark") {
  HomeExplorerScreen(viewModel: PreviewContainer.make().makeHomeViewModel())
    .previewEnvironment()
    .preferredColorScheme(.dark)
}

#Preview("Home - Light") {
  HomeExplorerScreen(viewModel: PreviewContainer.make().makeHomeViewModel())
    .previewEnvironment()
    .preferredColorScheme(.light)
}
