//
//  BugReportScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import SwiftUI

/// Settings → Report a Bug: a short form saved to `bug_reports` with the app and device details.
struct BugReportScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @FocusState private var focusedField: Field?
  @State private var viewModel: BugReportViewModel

  private enum Field {
    case title, description
  }

  // MARK: - Init
  init(viewModel: BugReportViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if viewModel.didSubmit {
        thanks
      } else {
        form
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Report a Bug")
    .navigationBarTitleDisplayMode(.inline)
    .animation(.easeInOut, value: viewModel.didSubmit)
    .sensoryFeedback(.success, trigger: viewModel.didSubmit) { _, sent in sent }
    .alert("Couldn't Send", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }

  // MARK: - Form
  private var form: some View {
    @Bindable var viewModel = viewModel

    return ScrollView {
      VStack(alignment: .leading, spacing: Spacing.xl) {
        VStack(alignment: .leading, spacing: Spacing.sm) {
          SectionHeader(title: "What happened?")
          categoryGrid
        }

        VStack(alignment: .leading, spacing: Spacing.sm) {
          SectionHeader(title: "Title")
          TextField("e.g. Map freezes on Petra", text: $viewModel.title)
            .focused($focusedField, equals: .title)
            .submitLabel(.next)
            .onSubmit { focusedField = .description }
            .padding(Spacing.md)
            .glassMorphism(cornerRadius: Radius.md)
        }

        VStack(alignment: .leading, spacing: Spacing.sm) {
          SectionHeader(title: "Details")
          TextField("What did you do, what did you expect, and what happened instead?",
                    text: $viewModel.description, axis: .vertical)
            .lineLimit(6...)
            .focused($focusedField, equals: .description)
            .padding(Spacing.md)
            .glassMorphism(cornerRadius: Radius.md)
          HStack {
            Text("Sent with Dalil \(viewModel.device.appVersion) · \(viewModel.device.osVersion) · \(viewModel.device.deviceModel)")
            Spacer(minLength: Spacing.xs)
            CharactersLeft(viewModel: viewModel)
          }
          .font(.caption)
          .foregroundStyle(.secondary)
        }

        SendButton(viewModel: viewModel) {
          focusedField = nil
          Task { await viewModel.submit() }
        }
      }
      .padding(Spacing.screen)
    }
    .scrollDismissesKeyboard(.interactively)
    .disabled(viewModel.isSubmitting)
  }

  private var categoryGrid: some View {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.sm), GridItem(.flexible(), spacing: Spacing.sm)],
              spacing: Spacing.sm) {
      ForEach(BugReportCategory.allCases, id: \.self) { category in
        let isSelected = viewModel.category == category
        Button {
          viewModel.category = category
        } label: {
          Label(category.title, systemImage: category.icon)
            .font(.subheadline.weight(.medium))
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .padding(.horizontal, Spacing.sm)
            .foregroundStyle(isSelected ? .white : Color.textPrimary)
            .background(
              RoundedRectangle(cornerRadius: Radius.sm)
                .fill(isSelected ? Color.accentBrand : Color.subtleFill)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .sensoryFeedback(.selection, trigger: viewModel.category)
  }

  // MARK: - Thanks
  private var thanks: some View {
    ContentUnavailableView {
      Label("Thanks for the report", systemImage: "checkmark.seal.fill")
        .foregroundStyle(Color.accentBrand)
    } description: {
      Text("We read every report and use it to make Dalil better.")
    }
    // Full-width primary button at the bottom, like the form's "Send Report".
    .safeAreaInset(edge: .bottom) {
      Button("Done") { appViewModel.router.pop() }
        .buttonStyle(RoundedGradientButtonStyle())
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.lg)
    }
  }
}

// MARK: - Typing
// The views that follow the text are on their own, so a keystroke redraws them and not the whole form.

private struct CharactersLeft: View {

  // MARK: - Properties
  let viewModel: BugReportViewModel

  // MARK: - Body
  var body: some View {
    Text(viewModel.remainingCharacters, format: .number)
      .monospacedDigit()
      .foregroundStyle(viewModel.remainingCharacters < 0 ? .red : .secondary)
      .accessibilityLabel("\(viewModel.remainingCharacters) characters left")
  }
}

private struct SendButton: View {

  // MARK: - Properties
  let viewModel: BugReportViewModel
  let onSend: () -> Void

  // MARK: - Body
  var body: some View {
    Button(action: onSend) {
      if viewModel.isSubmitting {
        ProgressView().tint(.white)
      } else {
        Label("Send Report", systemImage: "paperplane.fill")
      }
    }
    .buttonStyle(RoundedGradientButtonStyle())
    .disabled(!viewModel.canSubmit)
    .opacity(viewModel.canSubmit || viewModel.isSubmitting ? 1 : 0.5)
  }
}

// MARK: - Previews
#Preview {
  NavigationStack {
    BugReportScreen(viewModel: PreviewContainer.make().makeBugReportViewModel())
  }
  .previewEnvironment()
  .preferredColorScheme(.dark)
}
