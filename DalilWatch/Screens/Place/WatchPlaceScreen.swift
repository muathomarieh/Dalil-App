//
//  WatchPlaceScreen.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import MapKit
import SwiftUI

/// A place on the wrist: the essentials of the iPhone's place page, a map, and the oryx ready to
/// answer questions about it.
struct WatchPlaceScreen: View {

  // MARK: - Properties
  let place: Place
  let askOryx: (Place?) -> Void

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.sm) {
        PlaceImage(source: place.images.first)
          .frame(height: 96)
          .clipShape(RoundedRectangle(cornerRadius: Radius.md))

        VStack(alignment: .leading, spacing: 2) {
          Text(place.name)
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)
          Text(place.subtitle)
            .font(.footnote)
            .foregroundStyle(.secondary)
        }

        Button {
          askOryx(place)
        } label: {
          Label("Ask the oryx", systemImage: "waveform")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.accentBrand)

        facts

        Text(place.description)
          .font(.footnote)

        if !place.keyFacts.isEmpty {
          VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Key Facts")
              .font(.headline)
            ForEach(place.keyFacts, id: \.self) { fact in
              Label {
                Text(fact)
              } icon: {
                Image(systemName: "sparkle")
                  .foregroundStyle(Color.accentBrand)
              }
              .font(.footnote)
            }
          }
        }

        map
      }
    }
    .navigationTitle(place.location.city)
  }

  // MARK: - Subviews
  private var facts: some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      factRow(icon: "star.fill", tint: .yellow) {
        Text("\(place.rating.formatted(.number.precision(.fractionLength(1)))) (\(place.reviewCount))")
      }
      factRow(icon: "clock", tint: Color.accentBrand) {
        Text(place.todaysHours)
      }
      factRow(icon: "ticket", tint: Color.accentBrand) {
        Text(place.priceText)
      }
    }
    .font(.footnote)
  }

  private func factRow(icon: String, tint: Color, @ViewBuilder text: () -> some View) -> some View {
    HStack(spacing: Spacing.xs) {
      Image(systemName: icon)
        .foregroundStyle(tint)
        .frame(width: 18)
      text()
    }
  }

  private var map: some View {
    let coordinate = CLLocationCoordinate2D(latitude: place.location.latitude, longitude: place.location.longitude)
    return Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 6000, longitudinalMeters: 6000)),
               interactionModes: []) {
      Marker(place.name, systemImage: place.category.icon, coordinate: coordinate)
        .tint(Color.accentBrand)
    }
    .frame(height: 100)
    .clipShape(RoundedRectangle(cornerRadius: Radius.md))
    .accessibilityLabel(place.location.address)
  }
}

// MARK: - Previews
#Preview {
  NavigationStack {
    WatchPlaceScreen(place: SampleData.places[0], askOryx: { _ in })
  }
}
