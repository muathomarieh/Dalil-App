//
//  NewPasswordSheet.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import SwiftUI

/// Asks for a new password after the user opened a password-reset link (already signed in by it).
struct NewPasswordSheet: View {

  // MARK: - Private Properties
  @Environment(\.dismiss) private var dismiss
  @State private var viewModel: NewPasswordViewModel

  // MARK: - Init
  init(viewModel: NewPasswordViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    NavigationStack {
      VStack(alignment: .leading, spacing: Spacing.lg) {
        if viewModel.isSaved {
          ContentUnavailableView(
            "Password Changed",
            systemImage: "checkmark.shield.fill",
            description: Text("Use your new password the next time you sign in.")
          )
          Button("Done") { dismiss() }
            .buttonStyle(RoundedGradientButtonStyle())
        } else {
          Text("Choose a new password for your Dalil account. It needs at least 8 characters.")
            .font(.subheadline)
            .foregroundStyle(.secondary)

          AppTextField(type: .password, placeholder: "New password", text: $viewModel.password)
          AppTextField(type: .password, placeholder: "Confirm the new password", text: $viewModel.confirmation)

          if let errorMessage = viewModel.errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.circle.fill")
              .font(.footnote.weight(.medium))
              .foregroundStyle(.red)
          }

          Button {
            Task { await viewModel.save() }
          } label: {
            if viewModel.isSaving {
              ProgressView().tint(.white)
            } else {
              Text("Save Password")
            }
          }
          .buttonStyle(RoundedGradientButtonStyle())
          .disabled(!viewModel.canSave)

          Spacer()
        }
      }
      .padding(Spacing.xl)
      .background(Color.appBackground.ignoresSafeArea())
      .navigationTitle("New Password")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark") { dismiss() }
        }
      }
    }
    .presentationDetents([.medium, .large])
    .interactiveDismissDisabled(viewModel.isSaving)
  }
}

// MARK: - Previews
#Preview {
  Text("App")
    .sheet(isPresented: .constant(true)) {
      NewPasswordSheet(viewModel: PreviewContainer.make().makeNewPasswordViewModel())
    }
}
