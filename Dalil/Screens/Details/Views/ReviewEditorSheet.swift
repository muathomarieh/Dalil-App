//
//  ReviewEditorSheet.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import SwiftUI

/// "Write a review" / "Edit your review": pick 1–5 stars and add an optional short text.
struct ReviewEditorSheet: View {

  // MARK: - Properties
  let placeName: String
  @Bindable var viewModel: ReviewsViewModel

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @Environment(\.dismiss) private var dismiss
  @FocusState private var isTextFocused: Bool

  private var isEditing: Bool { viewModel.myReview != nil }

  // MARK: - Body
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Spacing.xl) {
          VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionHeader(title: "Your rating")
            StarPicker(rating: $viewModel.draft.rating)
          }

          VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionHeader(title: "Your review (optional)")
            TextField("What stood out at \(placeName)?", text: $viewModel.draft.text, axis: .vertical)
              .lineLimit(4...)
              .focused($isTextFocused)
              .padding(Spacing.md)
              .glassMorphism(cornerRadius: Radius.md)
            HStack {
              Spacer()
              CharactersLeft(viewModel: viewModel)
            }
            .font(.caption)
          }

          if let error = viewModel.editorError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
              .font(.subheadline)
              .foregroundStyle(.red)
          }
        }
        .padding(Spacing.screen)
      }
      .scrollDismissesKeyboard(.interactively)
      .background(Color.appBackground.ignoresSafeArea())
      .navigationTitle(isEditing ? "Edit your review" : "Write a review")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          if viewModel.isSaving {
            ProgressView()
          } else {
            SaveButton(viewModel: viewModel) {
              isTextFocused = false
              Task {
                if await viewModel.save() {
                  await appViewModel.refreshProgress()
                }
              }
            }
          }
        }
      }
      .disabled(viewModel.isSaving)
    }
    .presentationDetents([.medium, .large])
  }
}

// MARK: - Typing
// The views that follow the text are on their own, so a keystroke redraws them and not the sheet
// with its navigation bar.

private struct CharactersLeft: View {
  let viewModel: ReviewsViewModel

  var body: some View {
    Text(viewModel.remainingCharacters, format: .number)
      .monospacedDigit()
      .foregroundStyle(viewModel.remainingCharacters < 0 ? .red : .secondary)
      .accessibilityLabel("\(viewModel.remainingCharacters) characters left")
  }
}

private struct SaveButton: View {
  let viewModel: ReviewsViewModel
  let onSave: () -> Void

  var body: some View {
    Button("Save", action: onSave)
      .disabled(!viewModel.canSave)
  }
}

// MARK: - Star Picker
private struct StarPicker: View {
  @Binding var rating: Int

  var body: some View {
    HStack(spacing: Spacing.sm) {
      ForEach(ReviewDraft.ratingRange, id: \.self) { value in
        Button {
          rating = value
        } label: {
          Image(systemName: value <= rating ? "star.fill" : "star")
            .font(.title)
            .foregroundStyle(value <= rating ? Color.orange : Color.secondary)
            .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
            .contentShape(.rect)
            .symbolEffect(.bounce, value: rating == value)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(value) stars")
        .accessibilityAddTraits(value == rating ? .isSelected : [])
      }
    }
    .sensoryFeedback(.selection, trigger: rating)
  }
}

// MARK: - Previews
#Preview {
  Text("Details")
    .sheet(isPresented: .constant(true)) {
      ReviewEditorSheet(
        placeName: "Petra",
        viewModel: ReviewsViewModel(placeId: "petra", reviewService: PreviewContainer.make().reviewService)
      )
    }
    .previewEnvironment()
}
