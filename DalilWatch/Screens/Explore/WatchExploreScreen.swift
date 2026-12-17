//
//  WatchExploreScreen.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// Home on the watch: search, category chips and place cards, with the oryx one tap away.
struct WatchExploreScreen: View {

  // MARK: - Properties
  let askOryx: (Place?) -> Void

  // MARK: - Private Properties
  @State private var viewModel: WatchExploreViewModel

  // MARK: - Init
  init(viewModel: WatchExploreViewModel, askOryx: @escaping (Place?) -> Void) {
    _viewModel = State(initialValue: viewModel)
    self.askOryx = askOryx
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        TextField("Search places", text: $viewModel.searchQuery)
          .textContentType(nil)

        WatchCategoryChips(selection: $viewModel.selectedCategory)
          .padding(.horizontal, -Spacing.xs)

        content
      }
    }
    .navigationTitle("Explore")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          askOryx(nil)
        } label: {
          Image(.oryxIdle)
            .resizable()
            .scaledToFill()
            .frame(width: 40, height: 40)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.accentBrand, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ask the oryx")
      }
    }
    .task {
      if viewModel.places.isEmpty { await viewModel.loadData() }
    }
  }

  // MARK: - Content
  @ViewBuilder
  private var content: some View {
    if viewModel.isLoading && viewModel.places.isEmpty {
      ProgressView()
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.lg)
    } else if let errorMessage = viewModel.errorMessage, viewModel.places.isEmpty {
      VStack(spacing: Spacing.xs) {
        Label("Couldn't Load Places", systemImage: "wifi.exclamationmark")
          .font(.headline)
        Text(errorMessage)
          .font(.footnote)
          .foregroundStyle(.secondary)
        Button("Try Again") {
          Task { await viewModel.loadData() }
        }
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
    } else if viewModel.filteredPlaces.isEmpty {
      VStack(spacing: Spacing.xxs) {
        Image(systemName: viewModel.searchQuery.isEmpty ? viewModel.selectedCategory.icon : "magnifyingglass")
          .font(.title3)
          .foregroundStyle(Color.accentBrand)
        Text(viewModel.searchQuery.isEmpty ? "No \(viewModel.selectedCategory.title) Places Yet" : "No Results")
          .font(.headline)
        Text(viewModel.searchQuery.isEmpty ? "Try another category." : "Try a different place or city name.")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(.top, Spacing.sm)
    } else {
      ForEach(viewModel.filteredPlaces) { place in
        NavigationLink(value: place) {
          WatchPlaceCard(place: place)
        }
        .buttonStyle(.plain)
      }
    }
  }
}

// MARK: - Previews
#Preview {
  NavigationStack {
    WatchExploreScreen(viewModel: WatchContainer.inMemory().makeExploreViewModel(), askOryx: { _ in })
  }
}
