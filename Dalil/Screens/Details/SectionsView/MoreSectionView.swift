//
//  MoreSectionView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI
import MapKit

/// Location and weekly opening hours.
struct MoreSectionView: View {

  // MARK: - Properties
  let place: Place

  // MARK: - Private Properties
  private var schedule: [(day: String, hours: DaySchedule)] {
    let hours = place.openingHours
    return [
      ("Monday", hours.monday), ("Tuesday", hours.tuesday), ("Wednesday", hours.wednesday),
      ("Thursday", hours.thursday), ("Friday", hours.friday), ("Saturday", hours.saturday),
      ("Sunday", hours.sunday)
    ]
  }

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.lg) {
        VStack(alignment: .leading, spacing: Spacing.sm) {
          Text("Location")
            .font(.sectionTitle)
            .accessibilityAddTraits(.isHeader)
          Label("\(place.location.address), \(place.location.city)", systemImage: "mappin.and.ellipse")
            .font(.subheadline)
          Button(action: openInMaps) {
            Label("Open in Maps", systemImage: "map")
              .font(.subheadline.weight(.semibold))
              .frame(minHeight: Layout.minTapTarget)
          }
          .tint(Color.accentBrand)
        }

        VStack(alignment: .leading, spacing: Spacing.xs) {
          Text("Opening Hours")
            .font(.sectionTitle)
            .accessibilityAddTraits(.isHeader)
          ForEach(schedule, id: \.day) { entry in
            HStack {
              Text(entry.day)
                .foregroundStyle(.secondary)
              Spacer()
              Text(hoursText(entry.hours))
                .monospacedDigit()
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
          }
        }
        .padding()
        .glassMorphism(cornerRadius: Radius.md, shadowRadius: 0)
      }
      .foregroundStyle(.primary)
      .padding(.vertical, Spacing.md)
      .padding(.bottom, Spacing.xl)
    }
    .scrollIndicators(.hidden)
  }

  // MARK: - Helpers
  private func hoursText(_ day: DaySchedule) -> String {
    guard day.isOpen, let open = day.openTime, let close = day.closeTime else { return "Closed" }
    return "\(open)–\(close)"
  }

  private func openInMaps() {
    let location = CLLocation(latitude: place.location.latitude, longitude: place.location.longitude)
    let item = MKMapItem(location: location, address: nil)
    item.name = place.name
    item.openInMaps()
  }
}

// MARK: - Previews
#Preview {
  MoreSectionView(place: SampleData.places[0])
    .padding()
}
