//
//  ReviewsSectionView.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import SwiftUI

/// Average rating, the user's own review and everyone else's, newest first (paged).
struct ReviewsSectionView: View {

  // MARK: - Properties
  let place: Place
  @Bindable var viewModel: ReviewsViewModel

  // MARK: - Private Properties
  @State private var isConfirmingDelete = false

  // MARK: - Body
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: Spacing.md) {
        summary

        if let myReview = viewModel.myReview {
          SectionHeader(title: "Your review")
          ReviewRow(
            review: myReview,
            isMine: true,
            onEdit: viewModel.startWriting,
            onDelete: { isConfirmingDelete = true }
          )
        }

        content
      }
      .padding(.vertical, Spacing.md)
      .padding(.bottom, Spacing.xl)
    }
    .scrollIndicators(.hidden)
    .refreshable { await viewModel.refresh() }
    .task { await viewModel.load() }
    .sheet(isPresented: $viewModel.isEditorPresented) {
      ReviewEditorSheet(placeName: place.name, viewModel: viewModel)
    }
    .confirmationDialog("Delete your review?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
      Button("Delete Review", role: .destructive) {
        Task { await viewModel.deleteMyReview() }
      }
    } message: {
      Text("Your rating and text will be removed from \(place.name).")
    }
    .alert("Something Went Wrong", isPresented: Binding(
      get: { viewModel.errorMessage != nil && viewModel.hasLoaded },
      set: { if !$0 { viewModel.dismissError() } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }

  // MARK: - Summary
  private var summary: some View {
    HStack(alignment: .center, spacing: Spacing.md) {
      if place.reviewCount > 0 {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          Text(place.rating, format: .number.precision(.fractionLength(1)))
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .foregroundStyle(.primary)
          RatingStars(rating: place.rating)
          Text("\(place.reviewCount) reviews")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Average \(place.rating.formatted(.number.precision(.fractionLength(1)))) out of 5 from \(place.reviewCount) reviews")
      }
      // No reviews yet: no average and no empty stars (they would read as a 0.0 rating); the empty
      // state below invites the first review.

      Spacer(minLength: Spacing.xs)

      Button(action: viewModel.startWriting) {
        Label(viewModel.myReview == nil ? "Write a review" : "Edit your review",
              systemImage: viewModel.myReview == nil ? "square.and.pencil" : "pencil")
          .font(.subheadline.weight(.semibold))
          .padding(.horizontal, Spacing.md)
          .frame(minHeight: Layout.minTapTarget)
          .foregroundStyle(.white)
          .background(LinearGradient.coral, in: Capsule())
      }
      .buttonStyle(PressableButtonStyle())
      .disabled(!viewModel.hasLoaded)
    }
    .padding(Spacing.md)
    .glassMorphism(cornerRadius: Radius.md, shadowRadius: 0)
  }

  // MARK: - List
  @ViewBuilder
  private var content: some View {
    if !viewModel.hasLoaded {
      if let error = viewModel.errorMessage {
        ContentUnavailableView {
          Label("Couldn't Load Reviews", systemImage: "star.slash")
        } description: {
          Text(error)
        } actions: {
          Button("Try Again") {
            Task { await viewModel.refresh() }
          }
          .tint(Color.accentBrand)
        }
      } else {
        ProgressView()
          .frame(maxWidth: .infinity)
          .padding(.vertical, Spacing.xl)
      }
    } else if viewModel.isEmpty {
      ContentUnavailableView {
        Label("No Reviews Yet", systemImage: "star.bubble")
      } description: {
        Text("Been to \(place.name)? Be the first to rate it.")
      }
    } else {
      if !viewModel.reviews.isEmpty {
        SectionHeader(title: "From other travelers")
      }
      ForEach(viewModel.reviews) { review in
        ReviewRow(review: review)
          .onAppear {
            if review.id == viewModel.reviews.last?.id {
              Task { await viewModel.loadMore() }
            }
          }
      }
      if viewModel.isLoadingMore {
        ProgressView()
          .frame(maxWidth: .infinity)
      }
    }
  }
}

// MARK: - Previews
#Preview {
  ReviewsSectionView(
    place: SampleData.places[0],
    viewModel: ReviewsViewModel(placeId: "petra", reviewService: PreviewContainer.make().reviewService)
  )
  .padding()
  .previewEnvironment()
}
