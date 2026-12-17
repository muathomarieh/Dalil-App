//
//  PlaceOfTheDayWidget.swift
//  DalilWidgets
//
//  Created by Muath Omarieh on 17/12/2026.
//

import SwiftUI
import WidgetKit

/// A different heritage place every day, with its photo. Tapping opens the place in Dalil.
struct PlaceOfTheDayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: WidgetShared.placeOfTheDayKind, provider: PlaceOfTheDayProvider()) { entry in
      PlaceOfTheDayView(entry: entry)
    }
    .configurationDisplayName("Place of the Day")
    .description("A different heritage site of Jordan every day.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
  }
}

struct PlaceOfTheDayView: View {

  // MARK: - Properties
  let entry: PlaceOfTheDayEntry

  // MARK: - Private Properties
  @Environment(\.widgetFamily) private var family

  private var link: URL? {
    entry.place.map { DeepLink.place(id: $0.id).url }
  }

  // MARK: - Body
  var body: some View {
    Group {
      switch family {
      case .accessoryInline:
        Label(entry.place?.name ?? String(localized: "Place of the Day"), systemImage: "building.columns.fill")
      case .accessoryRectangular:
        rectangular
      default:
        card
      }
    }
    .widgetURL(link)
  }

  // MARK: - Home Screen
  private var card: some View {
    VStack(alignment: .leading, spacing: 2) {
      Spacer(minLength: 0)
      // On a badge: orange letters alone get lost on a bright photo.
      Text("Place of the Day")
        .font(.caption2.weight(.bold))
        .textCase(.uppercase)
        .lineLimit(1)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.accentBrand, in: Capsule())
        .padding(.bottom, 2)
      if let place = entry.place {
        Text(place.name)
          .font(family == .systemSmall ? .headline : .title2.bold())
          .lineLimit(2)
        Text(place.subtitle)
          .font(family == .systemSmall ? .caption : .subheadline)
          .lineLimit(family == .systemSmall ? 1 : 2)
          .opacity(0.9)
        if family != .systemSmall {
          Label(place.city, systemImage: "mappin.and.ellipse")
            .font(.caption)
            .opacity(0.8)
            .padding(.top, 2)
        }
      } else {
        Text("Open Dalil to discover today's place.")
          .font(.subheadline.weight(.semibold))
      }
    }
    .foregroundStyle(.white)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    .containerBackground(for: .widget) {
      ZStack {
        Color.darkSlate
        // The sample photo only when there's no place yet; a place without a photo keeps the plain background.
        if let photo = entry.photo ?? (entry.place == nil ? PlaceOfTheDayEntry.sample.photo : nil) {
          Image(uiImage: photo)
            .resizable()
            .widgetAccentedRenderingMode(.desaturated)
            .scaledToFill()
        }
        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom)
      }
    }
  }

  // MARK: - Lock Screen
  private var rectangular: some View {
    VStack(alignment: .leading, spacing: 0) {
      Label("Place of the Day", systemImage: "building.columns.fill")
        .font(.caption2.weight(.semibold))
        .widgetAccentable()
      Text(entry.place?.name ?? String(localized: "Open Dalil"))
        .font(.headline)
        .lineLimit(1)
      if let place = entry.place {
        Text(place.subtitle)
          .font(.caption)
          .lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .containerBackground(for: .widget) { Color.clear }
  }
}

// MARK: - Previews
#Preview(as: .systemSmall) {
  PlaceOfTheDayWidget()
} timeline: {
  PlaceOfTheDayEntry.sample
  PlaceOfTheDayEntry(date: .now, place: nil, photo: nil)
}

#Preview(as: .systemMedium) {
  PlaceOfTheDayWidget()
} timeline: {
  PlaceOfTheDayEntry.sample
}

#Preview(as: .accessoryRectangular) {
  PlaceOfTheDayWidget()
} timeline: {
  PlaceOfTheDayEntry.sample
}
