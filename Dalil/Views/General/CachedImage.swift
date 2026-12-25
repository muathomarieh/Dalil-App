//
//  CachedImage.swift
//  Dalil
//
//  Created by Muath Omarieh on 23/12/2026.
//

import SwiftUI

/// `AsyncImage` over `ImageCache`: a photo seen before appears at once, without a spinner, and works offline.
struct CachedImage<Content: View>: View {

  // MARK: - Properties
  let url: URL
  /// The longest side to decode, in pixels: about what the frame needs on a 3x screen.
  var maxPixelSize: Int
  /// Used when a photo that had to load appears.
  var animation: Animation?
  @ViewBuilder let content: (AsyncImagePhase) -> Content

  // MARK: - Private Properties
  @State private var loaded: (url: URL, phase: AsyncImagePhase)?

  // MARK: - Init
  init(url: URL, maxPixelSize: Int = 1400, animation: Animation? = nil,
       @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
    self.url = url
    self.maxPixelSize = maxPixelSize
    self.animation = animation
    self.content = content
  }

  // MARK: - Body
  var body: some View {
    content(phase)
      .task(id: url) { await load() }
  }

  private var phase: AsyncImagePhase {
    if let loaded, loaded.url == url { return loaded.phase }
    if let image = ImageCache.shared.cachedImage(for: url, maxPixelSize: maxPixelSize) {
      return .success(Image(uiImage: image))
    }
    return .empty
  }

  // MARK: - Private Methods
  private func load() async {
    // Kept in `loaded` too: the memory cache may drop it while it is on screen.
    if case .success = loaded?.phase, loaded?.url == url { return }
    let isInMemory = ImageCache.shared.cachedImage(for: url, maxPixelSize: maxPixelSize) != nil
    do {
      let image = try await ImageCache.shared.image(for: url, maxPixelSize: maxPixelSize)
      guard !Task.isCancelled else { return }
      withAnimation(isInMemory ? nil : animation) { loaded = (url, .success(Image(uiImage: image))) }
    } catch {
      guard !Task.isCancelled else { return }
      loaded = (url, .failure(error))
    }
  }
}

// MARK: - Previews
#Preview {
  CachedImage(url: URL(string: "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&h=400&fit=crop")!) { phase in
    if let image = phase.image {
      image.resizable().scaledToFill()
    } else {
      ProgressView()
    }
  }
  .frame(width: 200, height: 200)
  .clipped()
}
