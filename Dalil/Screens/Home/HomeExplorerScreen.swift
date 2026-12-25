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

      PlacesSection(viewModel: homeViewModel)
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
}

// MARK: - Places
/// The place cards, or what to show without any. On its own so typing in the search field redraws only this.
private struct PlacesSection: View {

  // MARK: - Properties
  let viewModel: HomeViewModel

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel

  // MARK: - Body
  var body: some View {
    if viewModel.isLoading && viewModel.places.isEmpty {
      ProgressView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if let errorMessage = viewModel.errorMessage, viewModel.places.isEmpty {
      ContentUnavailableView {
        Label("Couldn't Load Places", systemImage: "wifi.exclamationmark")
      } description: {
        Text(errorMessage)
      } actions: {
        Button("Try Again") {
          Task { await viewModel.loadData() }
        }
        .tint(Color.accentBrand)
      }
    } else {
      let places = viewModel.filteredPlaces
      if places.isEmpty {
        ContentUnavailableView(
          viewModel.searchQuery.isEmpty ? "No \(viewModel.selectedCategory.title) Places Yet" : "No Results",
          systemImage: viewModel.searchQuery.isEmpty ? viewModel.selectedCategory.icon : "magnifyingglass",
          description: Text(viewModel.searchQuery.isEmpty ? "Try another category." : "Try a different place or city name.")
        )
      } else {
        placesList(places)
      }
    }
  }

  private func placesList(_ places: [Place]) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.md) {
        Text("\(viewModel.selectedCategory.title) Places")
          .font(.sectionTitle)
          .foregroundStyle(.primary)
          .accessibilityAddTraits(.isHeader)

        // One card per row on iPhone; side by side on iPad and Mac.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: Spacing.md)], spacing: Spacing.md) {
          ForEach(places) { place in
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
      await viewModel.loadData()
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
