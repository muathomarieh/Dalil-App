//
//  AddEditProductScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Create or edit a listing: photos, kind (physical / experience), category, details, price, stock, city.
struct AddEditProductScreen: View {

  // MARK: - Private Properties
  @Environment(\.dismiss) private var dismiss
  @State private var viewModel: ProductEditorViewModel
  @State private var isHideConfirmationPresented = false

  // MARK: - Init
  init(viewModel: ProductEditorViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel
    // Checked once per redraw: after a failed save, every keystroke checks the whole listing again.
    let issues = viewModel.issues

    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        PhotoGridEditor(
          existingImageURLs: viewModel.existingImageURLs,
          newPhotos: viewModel.newPhotos,
          remainingSlots: viewModel.remainingPhotoSlots,
          error: issues[.photos],
          onAdd: viewModel.addPhotos,
          onRemoveExisting: viewModel.removeExistingImage,
          onRemoveNew: viewModel.removeNewPhoto
        )

        VStack(alignment: .leading, spacing: 8) {
          Text("WHAT ARE YOU LISTING?")
            .font(.caption.weight(.semibold))
            .latinTracking(0.6)
            .foregroundStyle(Color.textSecondary)
          Picker("Kind", selection: $viewModel.kind) {
            ForEach(ProductKind.sellerKinds) { kind in
              Label(kind == .physical ? "Physical item" : "Experience", systemImage: kind.symbolName).tag(kind)
            }
          }
          .pickerStyle(.segmented)
        }

        StoreFormPicker(label: "Category", selection: $viewModel.category,
                        options: ProductCategory.categories(for: viewModel.kind), title: { $0.title },
                        error: issues[.category])

        StoreFormField(label: "Title", placeholder: viewModel.kind == .physical ? "Hand-hammered silver cuff" : "Sunset jeep safari",
                       text: $viewModel.title, error: issues[.title], capitalization: .words)

        StoreFormField(label: "Description", placeholder: "Materials, size, what's included, how long it takes…",
                       text: $viewModel.description, error: issues[.description], axis: .vertical)

        ViewThatFits(in: .horizontal) {
          HStack(alignment: .top, spacing: 12) { priceAndStock(viewModel: viewModel, issues: issues) }
          VStack(alignment: .leading, spacing: 16) { priceAndStock(viewModel: viewModel, issues: issues) }
        }

        if viewModel.kind == .physical {
          Toggle("Made to order (no stock limit)", isOn: $viewModel.hasUnlimitedStock)
            .tint(Color.accentBrand)
            .font(.subheadline)
        }

        StoreFormPicker(label: viewModel.kind == .physical ? "Ships from" : "Takes place in",
                        selection: $viewModel.city, options: StoreCity.all, title: { $0 })

        Label("Buyers pay at checkout through our payment partner. Digital items can't be listed by sellers.", systemImage: "info.circle")
          .font(.caption)
          .foregroundStyle(Color.textSecondary)

        if viewModel.isEditing {
          Button(viewModel.isActive ? "Hide this listing" : "Show this listing again", role: viewModel.isActive ? .destructive : nil) {
            if viewModel.isActive {
              isHideConfirmationPresented = true
            } else {
              Task { await viewModel.toggleActive() }
            }
          }
          .font(.subheadline.weight(.semibold))
          .frame(maxWidth: .infinity)
          // On the button, so the iOS 26 popover points at it.
          .confirmationDialog("Hide this listing?", isPresented: $isHideConfirmationPresented, titleVisibility: .visible) {
            Button("Hide listing", role: .destructive) { Task { await viewModel.toggleActive() } }
          } message: {
            Text("Buyers won't see it anymore. You can show it again from the seller hub.")
          }
        }
      }
      .padding(Spacing.screen)
    }
    .scrollDismissesKeyboard(.interactively)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle(viewModel.isEditing ? "Edit listing" : "New listing")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom) {
      Button {
        Task { await viewModel.save() }
      } label: {
        if viewModel.isSaving { ProgressView().tint(.white) } else { Text(viewModel.isEditing ? "Save changes" : "Publish listing") }
      }
      .buttonStyle(StoreCTAButtonStyle())
      .disabled(viewModel.isSaving || viewModel.isLoading)
      .padding(.horizontal, Spacing.screen)
      .padding(.vertical, 10)
      .background(.bar)
    }
    .overlay {
      if viewModel.isLoading { ProgressView().controlSize(.large).tint(Color.accentBrand) }
    }
    .task { await viewModel.load() }
    .onChange(of: viewModel.didFinish) { _, finished in
      if finished { dismiss() }
    }
    .sensoryFeedback(.success, trigger: viewModel.didFinish) { _, new in new }
    .alert("Listing", isPresented: Binding(get: { viewModel.message != nil }, set: { if !$0 { viewModel.message = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.message ?? "")
    }
  }

  @ViewBuilder
  private func priceAndStock(viewModel: ProductEditorViewModel, issues: [ProductField: String]) -> some View {
    @Bindable var viewModel = viewModel
    StoreFormField(label: viewModel.kind == .experience ? "Price per person" : "Price", placeholder: "12.500",
                   text: $viewModel.priceText, error: issues[.price], keyboard: .decimalPad,
                   capitalization: .never, prefix: Money.defaultCurrency)
    if viewModel.tracksStock {
      StoreFormField(label: "In stock", placeholder: "5", text: $viewModel.stockText,
                     error: issues[.stock], keyboard: .numberPad, capitalization: .never)
    }
  }
}

// MARK: - Previews
#Preview("New listing") {
  let container = PreviewContainer.makeSeller()
  NavigationStack {
    AddEditProductScreen(viewModel: container.makeProductEditorViewModel(productId: nil))
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
