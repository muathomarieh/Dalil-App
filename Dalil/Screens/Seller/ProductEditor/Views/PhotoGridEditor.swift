//
//  PhotoGridEditor.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI
import PhotosUI

/// Up to 6 listing photos: kept (already uploaded) and new (picked, not uploaded yet). The first is the cover.
struct PhotoGridEditor: View {

  // MARK: - Properties
  let existingImageURLs: [String]
  let newPhotos: [PendingPhoto]
  let remainingSlots: Int
  let error: String?
  let onAdd: ([ImageUpload]) -> Void
  let onRemoveExisting: (String) -> Void
  let onRemoveNew: (PendingPhoto) -> Void

  @State private var pickerItems: [PhotosPickerItem] = []
  @State private var isLoadingPhotos = false

  private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("PHOTOS")
          .font(.caption.weight(.semibold))
          .latinTracking(0.6)
          .foregroundStyle(Color.textSecondary)
        Spacer()
        Text("\(existingImageURLs.count + newPhotos.count)/\(ProductDraft.maxImages)")
          .font(.caption.monospacedDigit())
          .foregroundStyle(Color.textSecondary)
      }

      LazyVGrid(columns: columns, spacing: 10) {
        ForEach(Array(existingImageURLs.enumerated()), id: \.element) { index, url in
          tile(isCover: index == 0, onRemove: { onRemoveExisting(url) }) {
            StoreImage(source: url, symbolScale: 0.4)
          }
        }
        ForEach(Array(newPhotos.enumerated()), id: \.element.id) { index, photo in
          tile(isCover: existingImageURLs.isEmpty && index == 0, onRemove: { onRemoveNew(photo) }) {
            NewPhotoImage(photo: photo)
          }
        }
        if remainingSlots > 0 {
          PhotosPicker(selection: $pickerItems, maxSelectionCount: remainingSlots, matching: .images) {
            Color.clear
              .aspectRatio(1, contentMode: .fit)
              .overlay { addTileLabel }
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Add photos, \(remainingSlots) remaining")
        }
      }

      if let error {
        Label(error, systemImage: "exclamationmark.circle.fill")
          .font(.caption)
          .foregroundStyle(.red)
      }
    }
    .onChange(of: pickerItems) { _, items in
      guard !items.isEmpty else { return }
      Task { await load(items) }
    }
  }

  // MARK: - Subviews

  private var addTileLabel: some View {
    VStack(spacing: 6) {
      if isLoadingPhotos {
        ProgressView()
      } else {
        Image(systemName: "camera.fill").font(.title3)
        Text("Add").font(.caption.weight(.semibold))
      }
    }
    .foregroundStyle(Color.accentBrand)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(Color.accentBrand.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
    )
    .contentShape(Rectangle())
  }

  private func tile<Content: View>(isCover: Bool, onRemove: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay { content() }
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(alignment: .bottomLeading) {
        if isCover {
          Text("Cover")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(LinearGradient.coral))
            .padding(6)
        }
      }
      .overlay(alignment: .topTrailing) {
        Button(action: { withAnimation(.snappy) { onRemove() } }) {
          Image(systemName: "xmark")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: 26, height: 26)
            .background(Circle().fill(.black.opacity(0.6)))
        }
        .padding(6)
        .accessibilityLabel("Remove photo")
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(isCover ? "Cover photo" : "Photo")
  }

  // MARK: - Helpers

  /// Re-encodes picks as JPEG (HEIC/PNG from the library) and keeps them under the 10 MB limit.
  private func load(_ items: [PhotosPickerItem]) async {
    isLoadingPhotos = true
    var uploads: [ImageUpload] = []
    for item in items {
      guard let data = try? await item.loadTransferable(type: Data.self),
            let image = UIImage(data: data),
            let jpeg = image.preparingThumbnail(of: fitted(image.size, maxSide: 2048))?.jpegData(compressionQuality: 0.85)
              ?? image.jpegData(compressionQuality: 0.8),
            jpeg.count <= ImageUpload.maxBytes else { continue }
      uploads.append(ImageUpload(data: jpeg, contentType: .jpeg))
    }
    pickerItems = []
    isLoadingPhotos = false
    withAnimation(.snappy) { onAdd(uploads) }
  }

  private func fitted(_ size: CGSize, maxSide: CGFloat) -> CGSize {
    let scale = min(1, maxSide / max(size.width, size.height, 1))
    return CGSize(width: size.width * scale, height: size.height * scale)
  }
}

// MARK: - New Photo
/// On its own so a photo is decoded once, not every time the form around the grid redraws.
private struct NewPhotoImage: View {

  // MARK: - Properties
  let photo: PendingPhoto

  // MARK: - Body
  var body: some View {
    if let image = UIImage(data: photo.upload.data) {
      Image(uiImage: image).resizable().scaledToFill()
    }
  }
}
