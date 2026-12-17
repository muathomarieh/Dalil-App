//
//  EmergencyScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import SwiftUI

/// Help in an emergency: call 911 (Jordan's number for police, ambulance and fire), see and share
/// where you are, and call or get directions to the nearest hospitals.
struct EmergencyScreen: View {

  // MARK: - Private Properties
  @State private var viewModel: EmergencyViewModel
  @Environment(\.openURL) private var openURL

  // MARK: - Init
  init(viewModel: EmergencyViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.xl) {
        callButton

        VStack(alignment: .leading, spacing: Spacing.sm) {
          SectionHeader(title: "Your Location")
          EmergencyLocationCard(state: viewModel.location) {
            Task { await viewModel.load() }
          }
        }

        hospitalsSection

        Text("In Jordan, 911 reaches the police, ambulance and civil defense (fire).")
          .font(.caption)
          .foregroundStyle(.secondary)
          .padding(.horizontal, Spacing.xs)
      }
      .padding(Spacing.screen)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Emergency")
    .navigationBarTitleDisplayMode(.inline)
    // Nothing covers the call button.
    .hidesVoiceAgent()
    .task { await viewModel.load() }
  }

  // MARK: - Call
  private var callButton: some View {
    Button {
      openURL(EmergencyNumber.callURL)
    } label: {
      HStack(spacing: Spacing.md) {
        Image(systemName: "phone.fill")
          .font(.title.weight(.semibold))
          .frame(width: 64, height: 64)
          .background(.white.opacity(0.2), in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          Text("Call \(EmergencyNumber.jordan)")
            .font(.title.bold())
          Text("Police · Ambulance · Fire")
            .font(.subheadline.weight(.medium))
            .opacity(0.9)
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(.white)
      .padding(Spacing.lg)
      .frame(maxWidth: .infinity)
      .background(
        LinearGradient(colors: [Color(red: 0.86, green: 0.15, blue: 0.15), Color(red: 0.70, green: 0.07, blue: 0.10)],
                       startPoint: .topLeading, endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: Radius.xl)
      )
      .shadow(color: .red.opacity(0.35), radius: 16, y: 8)
    }
    .buttonStyle(PressableButtonStyle())
    .accessibilityLabel("Call \(EmergencyNumber.jordan), police, ambulance and fire")
    .accessibilityHint("Starts a phone call")
  }

  // MARK: - Hospitals
  @ViewBuilder
  private var hospitalsSection: some View {
    switch viewModel.hospitals {
    case .waiting:
      EmptyView()
    case .searching:
      VStack(alignment: .leading, spacing: Spacing.sm) {
        SectionHeader(title: "Nearby Hospitals")
        ProgressView()
          .frame(maxWidth: .infinity, minHeight: 80)
          .glassMorphism(cornerRadius: Radius.md)
      }
    case .found(let hospitals):
      VStack(alignment: .leading, spacing: Spacing.sm) {
        SectionHeader(title: "Nearby Hospitals")
        if hospitals.isEmpty {
          Text("No hospitals found nearby. Call 911 for an ambulance.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .glassMorphism(cornerRadius: Radius.md)
        } else {
          VStack(spacing: 0) {
            ForEach(hospitals) { hospital in
              HospitalRow(hospital: hospital)
              if hospital != hospitals.last {
                Divider().padding(.leading, Spacing.md)
              }
            }
          }
          .glassMorphism(cornerRadius: Radius.md)
        }
      }
    case .failed:
      VStack(alignment: .leading, spacing: Spacing.sm) {
        SectionHeader(title: "Nearby Hospitals")
        Text("Couldn't search for hospitals. Check your connection, or call 911 for an ambulance.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(Spacing.md)
          .glassMorphism(cornerRadius: Radius.md)
      }
    }
  }
}

// MARK: - Previews
#Preview("Emergency - Dark") {
  NavigationStack {
    EmergencyScreen(viewModel: EmergencyViewModel(service: PreviewEmergencyService()))
  }
  .previewEnvironment()
  .preferredColorScheme(.dark)
}

#Preview("Emergency - Location Off") {
  NavigationStack {
    EmergencyScreen(viewModel: EmergencyViewModel(service: PreviewEmergencyService(location: .failure(.denied))))
  }
  .previewEnvironment()
  .preferredColorScheme(.light)
}
