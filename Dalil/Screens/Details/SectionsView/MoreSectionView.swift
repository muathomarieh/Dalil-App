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
    let days = Calendar.current.standaloneWeekdaySymbols // Sunday first
    return [
      (days[1], hours.monday), (days[2], hours.tuesday), (days[3], hours.wednesday),
      (days[4], hours.thursday), (days[5], hours.friday), (days[6], hours.saturday),
      (days[0], hours.sunday)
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

          mapPreview

          HStack(spacing: Spacing.sm) {
            Button { openInMaps(directions: true) } label: {
              mapButtonLabel("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .foregroundStyle(.white)
                .background(LinearGradient.coral, in: RoundedRectangle(cornerRadius: Radius.md))
            }
            Button { openInMaps(directions: false) } label: {
              mapButtonLabel("Open in Maps", systemImage: "map.fill")
                .foregroundStyle(Color.accentBrand)
                .background(Color.accentBrand.opacity(0.15), in: RoundedRectangle(cornerRadius: Radius.md))
            }
          }
          .buttonStyle(PressableButtonStyle())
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

  // MARK: - Map
  /// A still preview of where the place is; tapping it opens Apple Maps.
  private var mapPreview: some View {
    let coordinate = CLLocationCoordinate2D(latitude: place.location.latitude, longitude: place.location.longitude)
    let shape = RoundedRectangle(cornerRadius: Radius.md)

    return Map(initialPosition: .region(MKCoordinateRegion(
      center: coordinate,
      span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
    )), interactionModes: []) {
      Marker(place.name, systemImage: "building.columns.fill", coordinate: coordinate)
        .tint(Color.accentBrand)
    }
    .mapStyle(.standard(pointsOfInterest: .excludingAll))
    .frame(height: 180)
    .clipShape(shape)
    .overlay(shape.stroke(LinearGradient.borderGradient, lineWidth: 1))
    .contentShape(shape)
    .onTapGesture { openInMaps(directions: false) }
    .accessibilityElement()
    .accessibilityLabel("Map of \(place.name)")
    .accessibilityHint("Opens Apple Maps")
    .accessibilityAddTraits(.isButton)
  }

  /// Same size for both map buttons, so they line up side by side.
  private func mapButtonLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
    Label(title, systemImage: systemImage)
      .font(.subheadline.weight(.semibold))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity, minHeight: 52)
  }

  // MARK: - Helpers
  private func hoursText(_ day: DaySchedule) -> String {
    guard day.isOpen, let open = day.openTime, let close = day.closeTime else { return String(localized: "Closed") }
    return DaySchedule.timeRange(open: open, close: close)
  }

  /// Opens Apple Maps on the place; with `directions`, straight into a route from the user's location.
  private func openInMaps(directions: Bool) {
    let location = CLLocation(latitude: place.location.latitude, longitude: place.location.longitude)
    let item = MKMapItem(location: location, address: nil)
    item.name = place.name
    let options = directions ? [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault] : nil
    item.openInMaps(launchOptions: options)
  }
}

// MARK: - Previews
#Preview {
  MoreSectionView(place: SampleData.places[0])
    .padding()
}
