//
//  FlippableCardView.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Scrapbook-style card that flips to its back on tap.
struct FlippableCardView<Front: View, Back: View>: View {

  // MARK: - Properties
  let decoration: Decoration
  @ViewBuilder let front: () -> Front
  @ViewBuilder let back: () -> Back

  // MARK: - Private Properties
  @State private var isFlipped = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  // MARK: - Body
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Radius.md)

    ZStack(alignment: .top) {
      Group {
        if isFlipped {
          back()
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        } else {
          front()
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(.secondarySystemGroupedBackground))
      .clipShape(shape)
      .overlay(shape.stroke(LinearGradient.borderGradient, lineWidth: 1))
      .shadow(color: .black.opacity(0.15), radius: 5, x: 0, y: 2)
      .rotation3DEffect(
        .degrees(isFlipped ? 180 : 0),
        axis: (x: 0, y: 1, z: 0),
        anchor: .center,
        perspective: 0.8
      )
      .contentShape(shape)
      .onTapGesture(perform: flip)
      .accessibilityElement(children: .contain)
      .accessibilityAction(named: isFlipped ? "Show front" : "Show trip details", flip)

      decorationView
    }
  }

  // MARK: - Actions
  private func flip() {
    withAnimation(reduceMotion ? .none : .easeInOut(duration: 0.5)) {
      isFlipped.toggle()
    }
  }

  // MARK: - Decoration
  @ViewBuilder
  private var decorationView: some View {
    switch decoration {
    case .pin(let color):
      Image(systemName: "pin.fill")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(height: 24)
        .foregroundStyle(color)
        .rotationEffect(.degrees(12))
        .shadow(color: .black.opacity(0.2), radius: 1, x: 1, y: 1)
        .offset(x: 20, y: -6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    case .tape:
      Rectangle()
        .fill(Color.yellow.opacity(0.4))
        .frame(width: 60, height: 15)
        .rotationEffect(.degrees(-3))
        .offset(y: -6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    case .none:
      EmptyView()
    }
  }
}

// MARK: - Post Decoration
extension Post {
  /// A stable pin or tape for this post, so it doesn't change between renders or launches.
  var decoration: Decoration {
    let options: [Decoration] = [.tape, .pin(color: .red), .pin(color: .blue), .pin(color: .green), .pin(color: .purple)]
    let seed = id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
    return options[seed % options.count]
  }
}

// MARK: - Previews
#Preview("FlippableCardView") {
  ZStack {
    Color.appBackground.ignoresSafeArea()
    VStack(spacing: Spacing.xl) {
      FlippableCardView(decoration: .pin(color: .red)) {
        QuotePostView(post: SampleData.posts[0], onLike: {}, onVisit: {})
      } back: {
        CardBackView(post: SampleData.posts[0], onVisit: {})
      }
      FlippableCardView(decoration: .tape) {
        QuotePostView(post: SampleData.posts[1], onLike: {}, onVisit: nil)
      } back: {
        CardBackView(post: SampleData.posts[1], onVisit: nil)
      }
    }
    .padding()
  }
}
