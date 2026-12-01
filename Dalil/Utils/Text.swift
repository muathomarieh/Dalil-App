//
//  Text.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

extension Int {
  /// Compact, localized count: 950 → "950", 1220 → "1.2K".
  var compactFormatted: String {
    formatted(.number.notation(.compactName))
  }
}
