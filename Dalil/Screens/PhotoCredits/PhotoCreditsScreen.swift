//
//  PhotoCreditsScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import SwiftUI

/// Attribution for the place photos from Wikimedia Commons, as their CC BY / CC BY-SA licences require.
struct PhotoCreditsScreen: View {

  // MARK: - Properties
  var credits: [PhotoCredit] = PhotoCredit.all

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.md) {
        Text("Place photos come from Wikimedia Commons and are used under Creative Commons licences.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.leading)

        VStack(spacing: 0) {
          ForEach(credits) { credit in
            row(credit)
            if credit.id != credits.last?.id {
              Divider().padding(.leading, Spacing.md)
            }
          }
        }
        .glassMorphism()
      }
      .padding(Spacing.screen)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Photo Credits")
    .navigationBarTitleDisplayMode(.inline)
  }

  // MARK: - Subviews
  private func row(_ credit: PhotoCredit) -> some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      Link(destination: credit.sourceURL) {
        Text(verbatim: credit.title)
          .font(.body.weight(.medium))
          .foregroundStyle(.primary)
          .multilineTextAlignment(.leading)
      }
      Text("By \(credit.author)")
        .font(.subheadline)
        .foregroundStyle(.secondary)
      HStack(spacing: Spacing.xxs) {
        Link(credit.license, destination: credit.licenseURL)
          .font(.subheadline.weight(.semibold))
          .tint(Color.accentBrand)
        Text("· via Wikimedia Commons, resized")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, Spacing.sm)
    .padding(.horizontal, Spacing.md)
  }
}

// MARK: - Previews
#Preview {
  NavigationStack {
    PhotoCreditsScreen()
  }
}
