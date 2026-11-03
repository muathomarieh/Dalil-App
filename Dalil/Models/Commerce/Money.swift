//
//  Money.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// An amount in a currency's minor unit (docs/API.md §0: never floating point).
/// JOD has 3 minor digits, so `Money(minorUnits: 12_500, currency: "JOD")` is 12.500 JOD.
nonisolated struct Money: Hashable, Sendable {

  // MARK: - Properties
  let minorUnits: Int
  /// ISO-4217 code, e.g. `JOD`.
  let currency: String

  static let defaultCurrency = "JOD"

  // MARK: - Init
  init(minorUnits: Int, currency: String = Money.defaultCurrency) {
    self.minorUnits = minorUnits
    self.currency = currency.uppercased()
  }

  static func zero(_ currency: String = Money.defaultCurrency) -> Money {
    Money(minorUnits: 0, currency: currency)
  }

  /// Parses user input such as `"12.5"` (in `locale`) into minor units.
  /// Returns `nil` for negative amounts, garbage, or more fraction digits than the currency allows.
  init?(parsing text: String, currency: String = Money.defaultCurrency, locale: Locale = .current) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty,
          let amount = Decimal(string: trimmed, locale: locale) ?? Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX")),
          amount >= 0 else { return nil }

    let digits = Money.minorDigits(for: currency)
    var scaled = amount * Money.scale(digits)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &scaled, 0, .plain)
    guard rounded == scaled, rounded <= Decimal(Int.max / 2) else { return nil }

    self.init(minorUnits: NSDecimalNumber(decimal: rounded).intValue, currency: currency)
  }

  // MARK: - Amount

  /// Minor digits per ISO-4217 (JOD, KWD, BHD… use 3; JPY uses 0; most use 2).
  static func minorDigits(for currency: String) -> Int {
    switch currency.uppercased() {
    case "BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND":
      return 3
    case "JPY", "KRW", "VND", "CLP", "ISK", "UGX", "XAF", "XOF":
      return 0
    default:
      return 2
    }
  }

  var minorDigits: Int { Money.minorDigits(for: currency) }

  /// Exact decimal amount in major units (12_500 JOD minor → 12.5).
  var amount: Decimal {
    Decimal(sign: minorUnits < 0 ? .minus : .plus, exponent: -minorDigits, significand: Decimal(minorUnits.magnitude))
  }

  var isZero: Bool { minorUnits == 0 }

  // MARK: - Formatting

  /// Localized currency string. Whole amounts drop the fraction (`JOD 25`); others show every minor digit (`JOD 12.500`).
  func formatted(locale: Locale = .current) -> String {
    let isWhole = minorUnits % Money.scaleInt(minorDigits) == 0
    let style = Decimal.FormatStyle.Currency(code: currency, locale: locale)
      .precision(.fractionLength(isWhole ? 0 : minorDigits))
    return amount.formatted(style)
  }

  /// The amount without a currency symbol, for editing (`12.5`).
  func plainAmount(locale: Locale = .current) -> String {
    amount.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0...minorDigits)))
  }

  // MARK: - Arithmetic
  /// Carts and orders are single-currency (docs/API.md §7.4); mixing currencies is a programming error.
  static func + (lhs: Money, rhs: Money) -> Money {
    assert(lhs.currency == rhs.currency, "Cannot add \(lhs.currency) to \(rhs.currency)")
    return Money(minorUnits: lhs.minorUnits + rhs.minorUnits, currency: lhs.currency)
  }

  static func * (lhs: Money, quantity: Int) -> Money {
    Money(minorUnits: lhs.minorUnits * quantity, currency: lhs.currency)
  }

  // MARK: - Helpers
  private static func scale(_ digits: Int) -> Decimal {
    Decimal(sign: .plus, exponent: digits, significand: 1)
  }

  private static func scaleInt(_ digits: Int) -> Int {
    (0..<digits).reduce(1) { value, _ in value * 10 }
  }
}
