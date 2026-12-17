//
//  EmergencyWidget.swift
//  DalilWidgets
//
//  Created by Muath Omarieh on 17/12/2026.
//

import AppIntents
import SwiftUI
import WidgetKit

/// Opens Dalil's Emergency screen: call 911, share where you are, the nearest hospitals. A widget
/// can't place the call itself, so the big red button is one tap away inside the app.
struct EmergencyWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "Emergency", provider: StaticEntryProvider()) { _ in
      EmergencyView()
    }
    .configurationDisplayName("Emergency")
    .description("Call 911, share where you are and find the nearest hospitals.")
    .supportedFamilies([.systemSmall, .accessoryCircular])
  }
}

struct EmergencyView: View {

  // MARK: - Private Properties
  @Environment(\.widgetFamily) private var family

  // MARK: - Body
  var body: some View {
    Group {
      if family == .accessoryCircular {
        ZStack {
          AccessoryWidgetBackground()
          Image(systemName: "sos")
            .font(.title2.weight(.bold))
            .widgetAccentable()
        }
        .accessibilityLabel("Emergency")
        .containerBackground(for: .widget) { Color.clear }
      } else {
        small
      }
    }
    .widgetURL(DeepLink.emergency.url)
  }

  private var small: some View {
    VStack(alignment: .leading, spacing: 4) {
      Image(systemName: "phone.fill")
        .font(.title2.weight(.semibold))
        .frame(width: 48, height: 48)
        .background(.white.opacity(0.2), in: Circle())
        .accessibilityHidden(true)
      Spacer(minLength: 0)
      Text("SOS")
        .font(.title.bold())
      Text("Call \(EmergencyNumberText.jordan) · Hospitals")
        .font(.caption.weight(.medium))
        .lineLimit(2)
        .opacity(0.9)
    }
    .foregroundStyle(.white)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .containerBackground(for: .widget) {
      LinearGradient(colors: [Color(red: 0.86, green: 0.15, blue: 0.15), Color(red: 0.70, green: 0.07, blue: 0.10)],
                     startPoint: .topLeading, endPoint: .bottomTrailing)
    }
  }
}

/// Jordan's emergency number as the widgets print it (the app's `EmergencyNumber` isn't in this target).
enum EmergencyNumberText {
  static let jordan = "911"
}

/// Control Center (and the Action button): opens Dalil's Emergency screen.
struct EmergencyControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "EmergencyControl") {
      ControlWidgetButton(action: OpenURLIntent(DeepLink.emergency.url)) {
        Label("Dalil SOS", systemImage: "sos")
      }
    }
    .displayName("Emergency")
    .description("Call 911, share where you are and find the nearest hospitals.")
  }
}

// MARK: - Previews
#Preview(as: .systemSmall) {
  EmergencyWidget()
} timeline: {
  StaticEntryProvider.Entry(date: .now)
}
