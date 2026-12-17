//
//  WidgetSnapshotService.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import UIKit
import WidgetKit

// MARK: - Widget Snapshot Service Protocol
/// Keeps the Home Screen widgets' copy of the places (names and small photos) up to date.
protocol WidgetSnapshotServiceProtocol: Sendable {
  /// Saves the current places for the widgets and asks WidgetKit to redraw them. Never throws:
  /// on failure the widgets keep what they had.
  func refresh() async
}

/// Writes `WidgetSnapshot` and one small JPEG per place into the App Group container.
nonisolated final class WidgetSnapshotService: WidgetSnapshotServiceProtocol {

  // MARK: - Private Properties
  private let placeService: PlaceServiceProtocol
  private let session: URLSession
  /// Widest photo a widget shows (a large widget on the biggest iPad, in pixels).
  private let maxImageWidth: CGFloat = 700
  /// Photos are downloaded again after this long, in case the place's first photo changed.
  private let imageLifetime: TimeInterval = 7 * 24 * 60 * 60

  // MARK: - Init
  init(placeService: PlaceServiceProtocol, session: URLSession = .shared) {
    self.placeService = placeService
    self.session = session
  }

  // MARK: - Methods
  func refresh() async {
    guard WidgetShared.containerURL != nil,
          let page = try? await placeService.getPlaces(category: nil, query: nil, cursor: nil) else { return }
    var places: [WidgetPlace] = []
    for place in page.items {
      places.append(WidgetPlace(id: place.id, name: place.name, subtitle: place.subtitle,
                                city: place.location.city, imageFile: await savedPhoto(of: place)))
    }
    let snapshot = WidgetSnapshot(places: places, updatedAt: .now)
    guard snapshot.places != WidgetShared.loadSnapshot()?.places else { return }
    try? WidgetShared.save(snapshot)
    WidgetCenter.shared.reloadAllTimelines()
  }

  // MARK: - Private Methods
  /// The file name of a small copy of the place's first photo, downloading it when missing or old.
  private func savedPhoto(of place: Place) async -> String? {
    guard let source = place.images.first else { return nil }
    let file = "place-\(place.id.filter { $0.isLetter || $0.isNumber || $0 == "-" }).jpg"
    guard let target = WidgetShared.imageURL(named: file) else { return nil }
    let modified = (try? target.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    if let modified, modified.timeIntervalSinceNow > -imageLifetime { return file }

    let image: UIImage?
    if let bundled = UIImage(named: source) {
      image = bundled
    } else if let url = URL(string: source), url.scheme?.hasPrefix("http") == true,
              let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 {
      image = UIImage(data: data)
    } else {
      image = nil
    }
    guard let image, let jpeg = await Self.thumbnail(of: image, maxWidth: maxImageWidth) else {
      // Offline: keep an older copy rather than none.
      return modified == nil ? nil : file
    }
    do {
      try jpeg.write(to: target, options: .atomic)
      return file
    } catch {
      return modified == nil ? nil : file
    }
  }

  private static func thumbnail(of image: UIImage, maxWidth: CGFloat) async -> Data? {
    let pixelWidth = image.size.width * image.scale
    let scale = min(1, maxWidth / max(pixelWidth, 1))
    let size = CGSize(width: image.size.width * image.scale * scale, height: image.size.height * image.scale * scale)
    let thumbnail = await image.byPreparingThumbnail(ofSize: size) ?? image
    return thumbnail.jpegData(compressionQuality: 0.75)
  }
}
