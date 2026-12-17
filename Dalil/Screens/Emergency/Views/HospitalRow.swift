//
//  HospitalRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import MapKit
import SwiftUI

/// A nearby hospital: name and distance, with Call (when Maps has its number) and Directions.
struct HospitalRow: View {

  // MARK: - Properties
  let hospital: NearbyHospital

  // MARK: - Private Properties
  @Environment(\.openURL) private var openURL

  private var distanceText: String {
    Measurement(value: hospital.distance, unit: UnitLength.meters)
      .formatted(.measurement(width: .abbreviated, usage: .road))
  }

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.sm) {
      SettingIcon(systemName: "cross.case.fill", accent: .red)

      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(hospital.name)
          .font(.body.weight(.medium))
          .lineLimit(2)
        Text(distanceText)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)

      Spacer(minLength: Spacing.xs)

      if let callURL = hospital.callURL {
        Button { openURL(callURL) } label: {
          Image(systemName: "phone.fill")
            .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
            .background(Color.green.opacity(0.18), in: Circle())
            .foregroundStyle(.green)
        }
        .accessibilityLabel("Call \(hospital.name)")
      }
      Button(action: openDirections) {
        Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
          .background(Color.accentBrand.opacity(0.15), in: Circle())
          .foregroundStyle(Color.accentBrand)
      }
      .accessibilityLabel("Directions to \(hospital.name)")
    }
    .buttonStyle(PressableButtonStyle())
    .padding(.vertical, Spacing.sm)
    .padding(.horizontal, Spacing.md)
  }

  // MARK: - Private Methods
  /// Apple Maps, straight into driving directions from where the user is.
  private func openDirections() {
    let item = MKMapItem(location: CLLocation(latitude: hospital.latitude, longitude: hospital.longitude), address: nil)
    item.name = hospital.name
    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
  }
}

// MARK: - Previews
#Preview {
  VStack(spacing: 0) {
    ForEach(PreviewEmergencyService.sampleHospitals) { HospitalRow(hospital: $0) }
  }
  .glassMorphism(cornerRadius: Radius.md)
  .padding()
}
