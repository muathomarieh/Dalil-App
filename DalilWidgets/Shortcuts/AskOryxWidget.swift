//
//  AskOryxWidget.swift
//  DalilWidgets
//
//  Created by Muath Omarieh on 17/12/2026.
//

import SwiftUI
import WidgetKit

/// One tap to ask the oryx guide: opens Dalil with the oryx already listening.
struct AskOryxWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "AskOryx", provider: StaticEntryProvider()) { _ in
      AskOryxView()
    }
    .configurationDisplayName("Ask Dalil")
    .description("Opens Dalil with the oryx guide listening for your question.")
    .supportedFamilies([.systemSmall, .accessoryCircular])
  }
}

struct AskOryxView: View {

  // MARK: - Private Properties
  @Environment(\.widgetFamily) private var family

  // MARK: - Body
  var body: some View {
    Group {
      if family == .accessoryCircular {
        ZStack {
          AccessoryWidgetBackground()
          Image(systemName: "bubble.left.and.text.bubble.right.fill")
            .font(.title3)
            .widgetAccentable()
        }
        .accessibilityLabel("Ask Dalil")
        .containerBackground(for: .widget) { Color.clear }
      } else {
        small
      }
    }
    .widgetURL(DeepLink.askGuide.url)
  }

  private var small: some View {
    VStack(alignment: .leading, spacing: 2) {
      // The oryx in its round bubble, as it floats in the app (the artwork has a dark background).
      Image(.oryxHappy)
        .resizable()
        .widgetAccentedRenderingMode(.fullColor)
        .scaledToFill()
        .frame(width: 64, height: 64)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 2))
        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .accessibilityHidden(true)
      Text("Ask Dalil")
        .font(.headline)
      Text("About any place in Jordan")
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .opacity(0.9)
    }
    .foregroundStyle(.white)
    .containerBackground(for: .widget) { LinearGradient.coral }
  }
}

/// A single never-changing entry, for widgets that are only a shortcut into the app.
struct StaticEntryProvider: TimelineProvider {
  struct Entry: TimelineEntry {
    let date: Date
  }

  func placeholder(in context: Context) -> Entry { Entry(date: .now) }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: .now))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    completion(Timeline(entries: [Entry(date: .now)], policy: .never))
  }
}

// MARK: - Previews
#Preview(as: .systemSmall) {
  AskOryxWidget()
} timeline: {
  StaticEntryProvider.Entry(date: .now)
}
