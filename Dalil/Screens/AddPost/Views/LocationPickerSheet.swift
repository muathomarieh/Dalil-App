//
//  LocationPickerSheet.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import SwiftUI

/// Tag one of Dalil's places (the card then links to it) or keep a free-text location.
struct LocationPickerSheet: View {

  // MARK: - Properties
  @Bindable var viewModel: AddPostViewModel

  // MARK: - Private Properties
  @Environment(\.dismiss) private var dismiss

  // MARK: - Body
  var body: some View {
    NavigationStack {
      List {
        if !trimmedQuery.isEmpty {
          Section {
            Button {
              viewModel.setCustomLocation(trimmedQuery)
              dismiss()
            } label: {
              Label("Use “\(trimmedQuery)”", systemImage: "mappin.and.ellipse")
            }
          } footer: {
            Text("Shown on your post without a link.")
          }
        }

        Section("Places on Dalil") {
          if viewModel.isSearchingPlaces && viewModel.placeResults.isEmpty {
            ProgressView()
              .frame(maxWidth: .infinity)
          } else if viewModel.placeResults.isEmpty {
            Text("No matching places")
              .foregroundStyle(.secondary)
          } else {
            ForEach(viewModel.placeResults) { place in
              placeRow(place)
            }
          }
        }
      }
      .searchable(
        text: $viewModel.placeQuery,
        placement: .navigationBarDrawer(displayMode: .always),
        prompt: "Search places or type a location"
      )
      .navigationTitle("Location")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      .task(id: viewModel.placeQuery) {
        await viewModel.searchPlaces()
      }
    }
    .tint(Color.accentBrand)
  }

  // MARK: - Rows
  private func placeRow(_ place: Place) -> some View {
    Button {
      viewModel.tag(place)
      dismiss()
    } label: {
      HStack(spacing: Spacing.sm) {
        PlaceImage(source: place.images.first)
          .frame(width: 44, height: 44)
          .clipShape(RoundedRectangle(cornerRadius: Radius.xs))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(place.name)
            .foregroundStyle(.primary)
          Text(place.subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer(minLength: 0)
        if viewModel.taggedPlace?.id == place.id {
          Image(systemName: "checkmark")
            .foregroundStyle(Color.accentBrand)
            .accessibilityLabel("Selected")
        }
      }
    }
  }

  private var trimmedQuery: String {
    viewModel.placeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

// MARK: - Previews
#Preview {
  LocationPickerSheet(viewModel: PreviewContainer.make().makeAddPostViewModel())
}
