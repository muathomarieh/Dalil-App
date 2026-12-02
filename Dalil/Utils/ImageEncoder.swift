//
//  ImageEncoder.swift
//  Dalil
//
//  Created by Muath Omarieh on 18/02/2026.
//

import UIKit

/// Downscales photos so uploads stay well under the 10 MB limit.
/// Runs off the main actor: resizing a 48 MP photo would otherwise stall the UI.
nonisolated enum ImageEncoder {
  static let maxDimension: CGFloat = 2048

  @concurrent
  static func jpegUpload(from data: Data) async -> (upload: ImageUpload, preview: UIImage)? {
    guard let image = UIImage(data: data) else { return nil }
    return await jpegUpload(from: image)
  }

  /// Camera captures arrive as `UIImage`; drawing also bakes in their orientation.
  @concurrent
  static func jpegUpload(from image: UIImage) async -> (upload: ImageUpload, preview: UIImage)? {
    let longest = max(image.size.width, image.size.height)
    let scale = min(1, maxDimension / max(longest, 1))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    guard let data = resized.jpegData(compressionQuality: 0.8) else { return nil }
    return (ImageUpload(data: data, contentType: .jpeg), resized)
  }
}
