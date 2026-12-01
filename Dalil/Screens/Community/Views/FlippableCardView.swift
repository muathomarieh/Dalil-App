//
//  FlippableCardView.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Pin or tape stuck on top of a scrapbook card. It stays put while the card flips under it.
enum Decoration {
  case none
  case pin(color: Color)
  case tape
}

/// Scrapbook-style card that flips around its vertical axis on tap.
///
/// Both faces stay in the hierarchy and share one height (the taller face), so the card never
/// jumps when it turns. The hidden face swaps in at 90°, when the card is edge-on.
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
    MatchedHeightStack {
      card(front())
        .modifier(FlipFace(angle: isFlipped ? 180 : 0, isBack: false))
        .allowsHitTesting(!isFlipped)
        .accessibilityHidden(isFlipped)
      card(back())
        .modifier(FlipFace(angle: isFlipped ? 180 : 0, isBack: true))
        .allowsHitTesting(isFlipped)
        .accessibilityHidden(!isFlipped)
    }
    .contentShape(RoundedRectangle(cornerRadius: Radius.lg))
    .onTapGesture(perform: flip)
    .overlay(alignment: .top) { decorationView }
    .sensoryFeedback(.impact(weight: .light), trigger: isFlipped)
    .accessibilityElement(children: .contain)
    .accessibilityAction(named: isFlipped ? "Show photo" : "Show story", flip)
  }

  // MARK: - Card
  private func card(_ content: some View) -> some View {
    let shape = RoundedRectangle(cornerRadius: Radius.lg)
    return content
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(Color.surface)
      .clipShape(shape)
      .overlay(shape.stroke(LinearGradient.borderGradient, lineWidth: 1))
      .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 4)
  }

  // MARK: - Actions
  private func flip() {
    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.6, bounce: 0.2)) {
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
        .frame(height: 26)
        .foregroundStyle(color)
        .rotationEffect(.degrees(12))
        .shadow(color: .black.opacity(0.3), radius: 1, x: 1, y: 1)
        .offset(y: -12)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    case .tape:
      Rectangle()
        .fill(Color.yellow.opacity(0.45))
        .frame(width: 72, height: 18)
        .rotationEffect(.degrees(-4))
        .offset(x: -40, y: -8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    case .none:
      EmptyView()
    }
  }
}

// MARK: - Flip Face
/// Turns one face of the card. `angle` animates 0→180; each face is visible only on its half of the
/// turn, so the back is never seen mirrored and the front never shows through.
/// With Reduce Motion the faces cross-fade instead of rotating.
private nonisolated struct FlipFace: ViewModifier, Animatable {
  var angle: Double
  let isBack: Bool

  var animatableData: Double {
    get { angle }
    set { angle = newValue }
  }

  func body(content: Content) -> some View {
    FlipFaceBody(content: content, angle: angle, isBack: isBack)
  }
}

private struct FlipFaceBody<Content: View>: View {
  let content: Content
  let angle: Double
  let isBack: Bool

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let isVisible = isBack == (angle >= 90)
    if reduceMotion {
      content.opacity(isBack ? angle / 180 : 1 - angle / 180)
    } else {
      content
        .rotation3DEffect(
          .degrees(isBack ? angle - 180 : angle),
          axis: (x: 0, y: 1, z: 0),
          perspective: 0.45
        )
        .opacity(isVisible ? 1 : 0)
    }
  }
}

// MARK: - Matched Height Stack
/// Overlays its subviews and gives each the height of the tallest, so both card faces match.
private struct MatchedHeightStack: SwiftUI.Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
    return CGSize(
      width: proposal.width ?? sizes.map(\.width).max() ?? 0,
      height: sizes.map(\.height).max() ?? 0
    )
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for subview in subviews {
      subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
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
  ScrollView {
    VStack(spacing: Spacing.xxl) {
      ForEach(SampleData.posts.prefix(2)) { post in
        FlippableCardView(decoration: post.decoration) {
          PostCardFront(post: post, onLike: {})
        } back: {
          PostCardBack(post: post, onVisit: {})
        }
      }
    }
    .padding(Spacing.md)
    .padding(.top, Spacing.md)
  }
  .background(Color.appBackground)
}
