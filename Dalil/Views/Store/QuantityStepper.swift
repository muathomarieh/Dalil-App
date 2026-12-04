//
//  QuantityStepper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Compact − value + capsule. Adjustable for VoiceOver (swipe up / down).
struct QuantityStepper: View {

  // MARK: - Properties
  let value: Int
  var range: ClosedRange<Int> = 1...10
  /// What is being counted: guests for experiences, items otherwise.
  var unit: Unit = .items
  let onChange: (Int) -> Void

  enum Unit { case items, guests }

  // MARK: - Body
  var body: some View {
    HStack(spacing: 0) {
      stepButton(systemName: value <= range.lowerBound && range.lowerBound == 0 ? "trash" : "minus", delta: -1)
        .disabled(value <= range.lowerBound)

      Text(value, format: .number)
        .font(.body.weight(.semibold).monospacedDigit())
        .frame(minWidth: 32)
        .contentTransition(.numericText(value: Double(value)))

      stepButton(systemName: "plus", delta: 1)
        .disabled(value >= range.upperBound)
    }
    .padding(.horizontal, 4)
    .background(Capsule().fill(Color.subtleFill))
    .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
    .sensoryFeedback(.selection, trigger: value)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Quantity")
    .accessibilityValue(unit == .guests ? Text("\(value) guests") : Text("\(value) items"))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment where value < range.upperBound: onChange(value + 1)
      case .decrement where value > range.lowerBound: onChange(value - 1)
      default: break
      }
    }
  }

  private func stepButton(systemName: String, delta: Int) -> some View {
    Button {
      withAnimation(.snappy) { onChange(value + delta) }
    } label: {
      Image(systemName: systemName)
        .font(.subheadline.weight(.bold))
        .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(Color.accentBrand)
  }
}

// MARK: - Previews
#Preview {
  @Previewable @State var quantity = 2
  QuantityStepper(value: quantity, range: 0...5) { quantity = $0 }
    .padding()
}
